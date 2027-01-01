import Foundation
import Testing
import PlumeModels
import PlumeAppCore

@Test func offlineQueueSnapshotDecodesAllKindsAndStatuses() throws {
    let json = """
    {
      "items": [
        {
          "id": "mut-1",
          "account_id": "icloud",
          "account_display_name": "iCloud Mail",
          "message_id": "icloud:INBOX:302",
          "folder_path": "INBOX",
          "uid": 302,
          "subject": "Apple Studio Display Order",
          "kind": "move_message",
          "payload": {
            "type": "move_message",
            "to_folder": "Archive"
          },
          "status": "pending",
          "attempts": 2,
          "max_attempts": 8,
          "next_retry_ts": 1767000045,
          "last_error": "IMAP connection reset by peer",
          "created_at_ts": 1766999880,
          "updated_at_ts": 1767000000
        },
        {
          "id": "mut-2",
          "account_id": "work",
          "account_display_name": "Work AliMail",
          "message_id": "work:INBOX:201",
          "folder_path": "INBOX",
          "uid": 201,
          "subject": "Design Review",
          "kind": "set_flags",
          "payload": {
            "type": "set_flags",
            "starred": true
          },
          "status": "failed",
          "attempts": 8,
          "max_attempts": 8,
          "next_retry_ts": null,
          "last_error": "UID expunged",
          "created_at_ts": 1766999500,
          "updated_at_ts": 1767000000
        },
        {
          "id": "mut-3",
          "account_id": "gmail",
          "account_display_name": "Personal Gmail",
          "message_id": "gmail:INBOX:110",
          "folder_path": "INBOX",
          "uid": 110,
          "subject": "Stripe Receipt",
          "kind": "set_labels",
          "payload": {
            "type": "set_labels",
            "message_id_header": "<abc@stripe.com>",
            "added": ["Finance"],
            "removed": ["Old"]
          },
          "status": "retrying",
          "attempts": 1,
          "max_attempts": 8,
          "next_retry_ts": 1767000015,
          "last_error": null,
          "created_at_ts": 1766999990,
          "updated_at_ts": 1767000000
        },
        {
          "id": "mut-4",
          "account_id": "gmail",
          "account_display_name": "Personal Gmail",
          "message_id": "gmail:Trash:99",
          "folder_path": "Trash",
          "uid": 99,
          "subject": "Expired Promo",
          "kind": "delete_message",
          "payload": {
            "type": "delete_message"
          },
          "status": "pending",
          "attempts": 0,
          "max_attempts": 8,
          "next_retry_ts": 1767000015,
          "last_error": "timeout",
          "created_at_ts": 1767000000,
          "updated_at_ts": 1767000000
        }
      ],
      "pending_count": 3,
      "failed_count": 1,
      "total_count": 4
    }
    """.data(using: .utf8)!

    let snap = try JSONDecoder().decode(OfflineQueueSnapshot.self, from: json)
    #expect(snap.totalCount == 4)
    #expect(snap.pendingCount == 3)
    #expect(snap.failedCount == 1)
    #expect(snap.items[0].kind == .moveMessage)
    #expect(snap.items[0].payload == .moveMessage(toFolder: "Archive"))
    #expect(snap.items[1].status == .failed)
    #expect(snap.items[1].payload == .setFlags(read: nil, starred: true))
    #expect(snap.items[2].status == .retrying)
    #expect(
        snap.items[2].payload
            == .setLabels(messageIdHeader: "<abc@stripe.com>", added: ["Finance"], removed: ["Old"])
    )
    #expect(snap.items[3].kind == .deleteMessage)
    #expect(snap.items[3].payload == .deleteMessage)
}

@Test func daemonEventDecodesOfflineQueueUpdated() throws {
    let json = """
    {
      "type": "offline_queue_updated",
      "snapshot": {
        "items": [],
        "pending_count": 0,
        "failed_count": 0,
        "total_count": 0
      }
    }
    """.data(using: .utf8)!

    let event = DaemonEvent.decode(from: json)
    if case .offlineQueueUpdated(let snapshot) = event {
        #expect(snapshot.totalCount == 0)
    } else {
        Issue.record("Expected .offlineQueueUpdated event")
    }
}

@Test func offlineQueueLocalizationKeysHaveCompleteEnAndZhParity() {
    let requiredKeys = [
        "offline_queue.title",
        "offline_queue.empty",
        "offline_queue.retry_all",
        "offline_queue.retry_now",
        "offline_queue.discard",
        "offline_queue.status.pending",
        "offline_queue.status.retrying",
        "offline_queue.status.failed",
        "offline_queue.summary.pending",
        "offline_queue.summary.failed",
        "offline_queue.summary.mixed",
        "offline_queue.action.mark_read",
        "offline_queue.action.mark_unread",
        "offline_queue.action.star",
        "offline_queue.action.unstar",
        "offline_queue.action.update_flags",
        "offline_queue.action.move_to",
        "offline_queue.action.delete",
        "offline_queue.action.set_labels",
        "offline_queue.meta.next_retry",
        "offline_queue.meta.retrying",
        "offline_queue.meta.failed",
        "offline_queue.sidebar.pending",
        "offline_queue.sidebar.failed",
        "offline_queue.sidebar.mixed",
        "offline_queue.sidebar.inspect",
        "offline_queue.note",
    ]

    for key in requiredKeys {
        let en = L10n.string(key, localeCode: "en")
        let zh = L10n.string(key, localeCode: "zh-Hans")
        #expect(en != key, "Missing English localization for \(key)")
        #expect(zh != key, "Missing Simplified Chinese localization for \(key)")
        #expect(!en.isEmpty)
        #expect(!zh.isEmpty)
    }
}
