import Foundation
import Observation
import PlumeClient
import PlumeModels

struct RetentionEditorSession: Identifiable, Sendable {
    let id = UUID()
    var policy: RetentionPolicy
    var isEditingExisting: Bool
}

struct RetentionPreviewSession: Identifiable, Sendable {
    let id = UUID()
    let policy: RetentionPolicy
    var preview: RetentionPreview?
    var isLoading: Bool
    var errorMessage: String?
}

@MainActor
@Observable
final class RetentionController {
    var policies: [RetentionPolicy] = []
    var isLoading: Bool = false
    var busyPolicyIds: Set<String> = []
    var editorSession: RetentionEditorSession? = nil
    var previewSession: RetentionPreviewSession? = nil
    var statusMessage: String? = nil
    var errorMessage: String? = nil

    func refresh(store: AppStore) async {
        guard store.isConnected else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let result = try await store.client.listRetentionPolicies()
            policies = result.policies
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func openNewEditor(preset: RetentionPolicy? = nil, localeCode: String) {
        let draft = preset ?? RetentionPolicy(
            name: "",
            enabled: true,
            scope: .promotions,
            olderThanDays: 7,
            onlyIfRead: true,
            excludeStarred: true,
            excludePinned: true,
            excludeVip: true,
            action: .archive
        )
        editorSession = RetentionEditorSession(policy: draft, isEditingExisting: false)
    }

    func openEditEditor(_ policy: RetentionPolicy) {
        editorSession = RetentionEditorSession(policy: policy, isEditingExisting: true)
    }

    func savePolicy(_ policy: RetentionPolicy, store: AppStore) async -> Bool {
        guard store.isConnected else { return false }
        errorMessage = nil
        do {
            let saved = try await store.client.upsertRetentionPolicy(policy)
            if let idx = policies.firstIndex(where: { $0.id == saved.id }) {
                policies[idx] = saved
            } else {
                policies.append(saved)
            }
            let locale = store.effectiveLocaleCode
            statusMessage = RetentionL10n.format(
                "retention.toast.saved",
                localeCode: locale,
                saved.localizedDisplayName(localeCode: locale)
            )
            editorSession = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func toggleEnabled(_ policy: RetentionPolicy, store: AppStore) async {
        guard store.isConnected, !busyPolicyIds.contains(policy.id) else { return }
        busyPolicyIds.insert(policy.id)
        errorMessage = nil
        defer { busyPolicyIds.remove(policy.id) }
        var updated = policy
        updated.enabled.toggle()
        do {
            let saved = try await store.client.upsertRetentionPolicy(updated)
            if let idx = policies.firstIndex(where: { $0.id == saved.id }) {
                policies[idx] = saved
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deletePolicy(_ policy: RetentionPolicy, store: AppStore) async {
        guard store.isConnected, !busyPolicyIds.contains(policy.id) else { return }
        busyPolicyIds.insert(policy.id)
        errorMessage = nil
        defer { busyPolicyIds.remove(policy.id) }
        do {
            let res = try await store.client.deleteRetentionPolicy(policyId: policy.id)
            if res.deleted {
                policies.removeAll { $0.id == policy.id }
                let locale = store.effectiveLocaleCode
                statusMessage = RetentionL10n.format(
                    "retention.toast.deleted",
                    localeCode: locale,
                    policy.localizedDisplayName(localeCode: locale)
                )
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func openPreview(for policy: RetentionPolicy, store: AppStore) async {
        guard store.isConnected else { return }
        previewSession = RetentionPreviewSession(
            policy: policy,
            preview: nil,
            isLoading: true,
            errorMessage: nil
        )
        do {
            let preview = try await store.client.previewRetentionPolicy(
                policyId: policy.id,
                sampleLimit: 20
            )
            if previewSession?.policy.id == policy.id {
                previewSession?.preview = preview
                previewSession?.isLoading = false
            }
        } catch {
            if previewSession?.policy.id == policy.id {
                previewSession?.errorMessage = error.localizedDescription
                previewSession?.isLoading = false
            }
        }
    }

    func runSweep(for policy: RetentionPolicy, store: AppStore) async {
        guard store.isConnected, !busyPolicyIds.contains(policy.id) else { return }
        busyPolicyIds.insert(policy.id)
        errorMessage = nil
        defer { busyPolicyIds.remove(policy.id) }
        do {
            let result = try await store.client.runRetentionPolicy(policyId: policy.id)
            if let idx = policies.firstIndex(where: { $0.id == policy.id }) {
                policies[idx].lastRunTs = result.ranAtTs
                policies[idx].lastMatchedCount = result.affectedCount
            }
            let locale = store.effectiveLocaleCode
            let displayName = policy.localizedDisplayName(localeCode: locale)
            if result.affectedCount == 0 {
                statusMessage = RetentionL10n.format(
                    "retention.toast.swept_zero",
                    localeCode: locale,
                    displayName
                )
            } else {
                let key = result.action == .trash
                    ? "retention.toast.swept_trash"
                    : "retention.toast.swept_archive"
                statusMessage = RetentionL10n.format(
                    key,
                    localeCode: locale,
                    Int64(result.affectedCount),
                    displayName
                )
            }
            if previewSession?.policy.id == policy.id {
                previewSession = nil
            }
            if result.affectedCount > 0 {
                await store.loadMessages()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
