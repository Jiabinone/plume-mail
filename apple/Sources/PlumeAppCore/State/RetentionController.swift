import Foundation
import Observation
import PlumeClient
import PlumeModels

package struct RetentionEditorSession: Identifiable, Sendable {
    package let id = UUID()
    package var policy: RetentionPolicy
    package var isEditingExisting: Bool

    package init(
        policy: RetentionPolicy,
        isEditingExisting: Bool
    ) {
        self.policy = policy
        self.isEditingExisting = isEditingExisting
    }
}

package struct RetentionPreviewSession: Identifiable, Sendable {
    package let id = UUID()
    package let policy: RetentionPolicy
    package var preview: RetentionPreview?
    package var isLoading: Bool
    package var errorMessage: String?

    package init(
        policy: RetentionPolicy,
        preview: RetentionPreview?,
        isLoading: Bool,
        errorMessage: String?
    ) {
        self.policy = policy
        self.preview = preview
        self.isLoading = isLoading
        self.errorMessage = errorMessage
    }
}

@MainActor
@Observable
package final class RetentionController {
    package var policies: [RetentionPolicy] = []
    package var isLoading: Bool = false
    package var busyPolicyIds: Set<String> = []
    package var editorSession: RetentionEditorSession? = nil
    package var previewSession: RetentionPreviewSession? = nil
    package var statusMessage: String? = nil
    package var errorMessage: String? = nil

    package init() {}

    package func refresh(store: AppStore) async {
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

    package func openNewEditor(preset: RetentionPolicy? = nil, localeCode: String) {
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

    package func openEditEditor(_ policy: RetentionPolicy) {
        editorSession = RetentionEditorSession(policy: policy, isEditingExisting: true)
    }

    package func savePolicy(_ policy: RetentionPolicy, store: AppStore) async -> Bool {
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

    package func toggleEnabled(_ policy: RetentionPolicy, store: AppStore) async {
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

    package func deletePolicy(_ policy: RetentionPolicy, store: AppStore) async {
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

    package func openPreview(for policy: RetentionPolicy, store: AppStore) async {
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

    package func runSweep(for policy: RetentionPolicy, store: AppStore) async {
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
