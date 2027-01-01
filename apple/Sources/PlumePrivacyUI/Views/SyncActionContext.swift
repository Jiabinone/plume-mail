import Foundation
import PlumeModels

package enum SyncActionContext {
    package struct Account {
        let localeCode: String
        package let name: String
        package let fullName: String

        package init(name: String?, email: String?, localeCode: String) {
            self.localeCode = localeCode
            let email = email?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let displayName = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            if displayName.isEmpty {
                self.name = email.isEmpty
                    ? L10n.string("search.chip.account.unknown", localeCode: localeCode)
                    : email
                fullName = self.name
            } else {
                self.name = displayName
                if email.isEmpty || displayName.caseInsensitiveCompare(email) == .orderedSame {
                    fullName = displayName
                } else {
                    fullName = localeCode == "zh-Hans" ? "\(displayName)（\(email)）" : "\(displayName) (\(email))"
                }
            }
        }

        func syncTitle(state: SyncHealthState, isBusy: Bool) -> String {
            let key: String
            if isBusy {
                key = "diagnostics.sync_health.state.syncing"
            } else if state == .backoff || state == .error {
                key = "diagnostics.sync_health.retry"
            } else {
                key = "diagnostics.sync_health.sync_now"
            }
            return L10n.string(key, localeCode: localeCode)
        }

        package func syncLabel(state: SyncHealthState, isBusy: Bool) -> String {
            joined([syncTitle(state: state, isBusy: isBusy), fullName], localeCode: localeCode)
        }
    }

    package struct QueuedMutation {
        let localeCode: String
        package let account: Account
        package let subject: String
        let operation: String

        package init(
            item: OfflineMutationItem,
            accountName: String? = nil,
            accountEmail: String?,
            localeCode: String
        ) {
            self.localeCode = localeCode
            // 队列项可能没有账号或主题，只使用可展示的字段。
            account = Account(
                name: accountName ?? item.accountDisplayName,
                email: accountEmail,
                localeCode: localeCode
            )
            subject = item.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? L10n.string("common.no_subject", localeCode: localeCode)
                : item.subject
            operation = Self.operationTitle(for: item.payload, localeCode: localeCode)
        }

        func retryTitle(isBusy: Bool) -> String {
            L10n.string(isBusy ? "offline_queue.status.retrying" : "offline_queue.retry_now", localeCode: localeCode)
        }

        var discardTitle: String {
            L10n.string("offline_queue.discard", localeCode: localeCode)
        }

        package func retryLabel(isBusy: Bool) -> String {
            actionLabel(retryTitle(isBusy: isBusy))
        }

        package var discardLabel: String {
            actionLabel(discardTitle)
        }

        private func actionLabel(_ title: String) -> String {
            joined([title, operation, account.fullName, subject], localeCode: localeCode)
        }

        private static func operationTitle(for payload: OfflineMutationPayload, localeCode: String) -> String {
            let key: String
            switch payload {
            case .setFlags(let read, let starred):
                if let read, starred == nil {
                    key = read ? "offline_queue.action.mark_read" : "offline_queue.action.mark_unread"
                } else if let starred, read == nil {
                    key = starred ? "offline_queue.action.star" : "offline_queue.action.unstar"
                } else {
                    key = "offline_queue.action.update_flags"
                }
            case .moveMessage(let folder):
                return L10n.format("offline_queue.action.move_to", localeCode: localeCode, folder)
            case .deleteMessage:
                key = "offline_queue.action.delete"
            case .setLabels:
                key = "offline_queue.action.set_labels"
            }
            return L10n.string(key, localeCode: localeCode)
        }
    }

    private static func joined(_ parts: [String], localeCode: String) -> String {
        parts.joined(separator: localeCode == "zh-Hans" ? "，" : ", ")
    }
}
