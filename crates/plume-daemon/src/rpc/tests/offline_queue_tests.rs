use super::super::dispatch_rpc;
use super::super::offline_queue::{
    replay_offline_mutation_batch, spawn_overflow_offline_mutation_replay,
};
use crate::{DaemonState, demo};
use plume_core::{
    AccountId, FolderPath, MessageId, MessageSummary, MessageUid, OfflineMutationPayload,
    OfflineMutationStatus,
};
use plume_protocol::{ERR_INVALID_PARAMS, RpcRequest};
use plume_store::{EnqueueOfflineMutationInput, ListMessagesQuery};
use serde_json::{Value, json};
use std::sync::Arc;

use crate::{DaemonConfig, ServeMode};
use plume_core::{OfflineMutationKind, OfflineQueueSnapshot, Vault};
use plume_store::Store;
use std::collections::{HashMap, HashSet};
use std::path::PathBuf;
use std::time::Instant;
use tokio::sync::{Mutex, broadcast, watch};

async fn build_state(demo_mode: bool) -> (Arc<DaemonState>, PathBuf) {
    build_state_with_seed(demo_mode, true).await
}

async fn build_state_unseeded(demo_mode: bool) -> (Arc<DaemonState>, PathBuf) {
    build_state_with_seed(demo_mode, false).await
}

async fn build_state_with_seed(demo_mode: bool, seed_demo: bool) -> (Arc<DaemonState>, PathBuf) {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-oq-test-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    if seed_demo {
        demo::seed_demo_data(&store).await.unwrap();
    } else {
        store
            .upsert_account(plume_core::AccountConfig {
                id: AccountId::new("work"),
                display_name: "Work".to_owned(),
                email: plume_core::EmailAddress::new(
                    Some("Test User".to_owned()),
                    "work@example.com",
                ),
                color: plume_core::AccountColor::Blue,
                protocol: plume_core::AccountProtocol::ImapSmtp,
                imap: None,
                smtp: None,
                oauth: None,
                proxy: None,
                signature: None,
                enabled: true,
                sync_on_start: false,
                jmap_session_url: None,
                secret: None,
            })
            .await
            .unwrap();
    }
    let vault = Vault::open_in_dir(&dir).unwrap();
    let (events_tx, _) = broadcast::channel(64);
    let (shutdown_tx, _) = watch::channel(false);
    let (sync_config_tx, _) = watch::channel(0u64);
    let state = Arc::new(DaemonState {
        config: DaemonConfig {
            home_dir: dir.clone(),
            mode: ServeMode::Socket,
            socket_path: None,
            http_listen: None,
            api_token: None,
            webhook_secret: None,
            demo_mode,
        },
        store,
        vault,
        uploads_dir,
        events_tx,
        shutdown_tx,
        sync_config_tx,
        active_account_syncs: Mutex::new(HashSet::new()),
        started_at: Instant::now(),
        api_token: None,
        webhook_secret: None,
        oauth_sessions: Mutex::new(HashMap::new()),
        active_ai_streams: Mutex::new(HashMap::new()),
        label_sync_locks: std::sync::Mutex::new(HashMap::new()),
        offline_queue_lock: Mutex::new(()),
        sync_health: std::sync::Mutex::new(HashMap::new()),
    });
    (state, dir)
}

#[tokio::test]
async fn demo_offline_queue_list_retry_and_discard_work_end_to_end() {
    let (state, dir) = build_state(true).await;

    // 1. Demo mode pre-seeds 2 items (1 pending, 1 failed)
    let list_resp = dispatch_rpc(&state, RpcRequest::new("offline_queue.list", json!({}))).await;
    assert!(list_resp.error.is_none());
    let snap: OfflineQueueSnapshot = serde_json::from_value(list_resp.result.unwrap()).unwrap();
    assert_eq!(snap.total_count, 2);
    assert_eq!(snap.pending_count, 1);
    assert_eq!(snap.failed_count, 1);

    // 2. Retry pending item completes it immediately in demo mode
    let pending_id = snap
        .items
        .iter()
        .find(|i| i.status == OfflineMutationStatus::Pending)
        .unwrap()
        .id
        .clone();
    let retry_pending = dispatch_rpc(
        &state,
        RpcRequest::new(
            "offline_queue.retry_now",
            json!({ "mutation_id": pending_id }),
        ),
    )
    .await;
    assert!(retry_pending.error.is_none());
    let after_pending: OfflineQueueSnapshot =
        serde_json::from_value(retry_pending.result.unwrap()).unwrap();
    assert_eq!(after_pending.total_count, 1);
    assert_eq!(after_pending.failed_count, 1);

    // 3. Retry failed item transitions it to pending in demo mode
    let failed_id = after_pending.items[0].id.clone();
    let retry_failed = dispatch_rpc(
        &state,
        RpcRequest::new(
            "offline_queue.retry_now",
            json!({ "mutation_id": failed_id }),
        ),
    )
    .await;
    assert!(retry_failed.error.is_none());
    let after_failed: OfflineQueueSnapshot =
        serde_json::from_value(retry_failed.result.unwrap()).unwrap();
    assert_eq!(after_failed.total_count, 1);
    assert_eq!(after_failed.pending_count, 1);
    assert_eq!(after_failed.failed_count, 0);

    // 4. Discard removes remaining item cleanly
    let discard_resp = dispatch_rpc(
        &state,
        RpcRequest::new("offline_queue.discard", json!({ "mutation_id": failed_id })),
    )
    .await;
    assert!(discard_resp.error.is_none());
    let empty: OfflineQueueSnapshot = serde_json::from_value(discard_resp.result.unwrap()).unwrap();
    assert_eq!(empty.total_count, 0);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn real_mode_failed_remote_flag_update_enqueues_offline_mutation() {
    let (state, dir) = build_state(false).await;
    // Clear seeded demo queue items so we test fresh capture
    let existing = state.store.list_offline_mutations().await.unwrap();
    for item in existing.items {
        state.store.discard_offline_mutation(item.id).await.unwrap();
    }

    // Pick an existing seeded message; in real mode without vault credentials, remote sync fails
    // and must capture a SetFlags mutation into pending_mutations while still updating locally.
    let msgs = state
        .store
        .list_messages(ListMessagesQuery {
            smart_folder: None,
            account_id: Some(AccountId::new("icloud")),
            folder: Some(FolderPath::new("INBOX")),
            unread_only: false,
            sender: None,
            category_filter: None,
            label_id: None,
            limit: 1,
            offset: 0,
        })
        .await
        .unwrap();
    let target_id = msgs[0].id.clone();

    let resp = dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.set_flags",
            json!({
                "message_id": target_id,
                "flags": { "read": true, "starred": true }
            }),
        ),
    )
    .await;
    assert!(resp.error.is_none());

    let snap = state.store.list_offline_mutations().await.unwrap();
    assert_eq!(snap.total_count, 1);
    assert_eq!(snap.pending_count, 1);
    assert_eq!(snap.items[0].kind, OfflineMutationKind::SetFlags);
    assert_eq!(
        snap.items[0].payload,
        OfflineMutationPayload::SetFlags {
            read: Some(true),
            starred: Some(true),
        }
    );

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn offline_queue_retry_now_rejects_invalid_params_and_accepts_null() {
    let (state, dir) = build_state(true).await;

    let before = state.store.list_offline_mutations().await.unwrap();
    assert_eq!(before.total_count, 2);

    // Malformed params (wrong field type) must return ERR_INVALID_PARAMS and NOT retry all items.
    let bad_resp = dispatch_rpc(
        &state,
        RpcRequest::new("offline_queue.retry_now", json!({ "mutation_id": 12345 })),
    )
    .await;
    let err = bad_resp
        .error
        .expect("invalid params must return RPC error");
    assert_eq!(err.code, ERR_INVALID_PARAMS);

    // Queue state must be untouched after invalid params error.
    let after_bad = state.store.list_offline_mutations().await.unwrap();
    assert_eq!(after_bad.total_count, 2);
    assert_eq!(after_bad.pending_count, 1);
    assert_eq!(after_bad.failed_count, 1);

    // Null params must still work as "retry all".
    let null_resp = dispatch_rpc(
        &state,
        RpcRequest::new("offline_queue.retry_now", Value::Null),
    )
    .await;
    assert!(null_resp.error.is_none());

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn offline_move_followed_by_flags_and_labels_inherits_origin_folder_and_replays_first() {
    let (state, dir) = build_state_unseeded(false).await;
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    let acct = AccountId::new("work");
    let msg_id = MessageId::new("work:INBOX:501");

    // 1. Offline MoveMessage from INBOX -> Archive
    let mv = state
        .store
        .enqueue_offline_mutation(
            EnqueueOfflineMutationInput::new(
                acct.clone(),
                msg_id.clone(),
                FolderPath::new("INBOX"),
                MessageUid(501),
                "Moved then starred".to_owned(),
                OfflineMutationPayload::MoveMessage {
                    to_folder: FolderPath::new("Archive"),
                },
                Some("offline".to_owned()),
            ),
            now - 60,
        )
        .await
        .unwrap()
        .unwrap();

    // 2. Subsequent SetFlags & SetLabels arrive with the local destination folder "Archive"
    let flg = state
        .store
        .enqueue_offline_mutation(
            EnqueueOfflineMutationInput::new(
                acct.clone(),
                msg_id.clone(),
                FolderPath::new("Archive"),
                MessageUid(501),
                "Moved then starred".to_owned(),
                OfflineMutationPayload::SetFlags {
                    read: Some(true),
                    starred: Some(true),
                },
                Some("offline".to_owned()),
            ),
            now - 50,
        )
        .await
        .unwrap()
        .unwrap();

    let lbl = state
        .store
        .enqueue_offline_mutation(
            EnqueueOfflineMutationInput::new(
                acct.clone(),
                msg_id.clone(),
                FolderPath::new("Archive"),
                MessageUid(501),
                "Moved then starred".to_owned(),
                OfflineMutationPayload::SetLabels {
                    message_id_header: Some("<501@example.com>".to_owned()),
                    added: vec!["VIP".to_owned()],
                    removed: vec![],
                },
                Some("offline".to_owned()),
            ),
            now - 40,
        )
        .await
        .unwrap()
        .unwrap();

    // Both must inherit the pending MoveMessage's original remote folder "INBOX"
    assert_eq!(flg.folder_path.as_str(), "INBOX");
    assert_eq!(lbl.folder_path.as_str(), "INBOX");

    // Due replay ordering must place SetFlags & SetLabels BEFORE MoveMessage
    let due = state
        .store
        .list_due_offline_mutations(now + 1000, 20)
        .await
        .unwrap();
    let ids: Vec<&str> = due
        .iter()
        .filter(|i| i.message_id == msg_id)
        .map(|i| i.id.as_str())
        .collect();
    assert_eq!(ids, vec![flg.id.as_str(), lbl.id.as_str(), mv.id.as_str()]);

    // Force-retry ordering must match
    let forced = state
        .store
        .force_retry_offline_mutations(None, now)
        .await
        .unwrap();
    let forced_ids: Vec<&str> = forced
        .iter()
        .filter(|i| i.message_id == msg_id)
        .map(|i| i.id.as_str())
        .collect();
    assert_eq!(
        forced_ids,
        vec![flg.id.as_str(), lbl.id.as_str(), mv.id.as_str()]
    );

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn offline_queue_retry_now_recovers_lease_expired_retrying_item() {
    let (state, dir) = build_state_unseeded(false).await;
    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    let item = state
        .store
        .enqueue_offline_mutation(
            EnqueueOfflineMutationInput::new(
                AccountId::new("work"),
                MessageId::new("work:INBOX:701"),
                FolderPath::new("INBOX"),
                MessageUid(701),
                "Stale retrying item".to_owned(),
                OfflineMutationPayload::SetFlags {
                    read: Some(true),
                    starred: None,
                },
                Some("prior error".to_owned()),
            ),
            now - 900,
        )
        .await
        .unwrap()
        .unwrap();

    // Simulate a crashed replay that left the item stuck in 'retrying' 10 minutes ago
    let claimed = state
        .store
        .mark_offline_mutation_retrying(item.id.clone(), now - 600)
        .await
        .unwrap()
        .unwrap();
    assert_eq!(claimed.status, OfflineMutationStatus::Retrying);

    // retry_now must requeue the lease-expired 'retrying' row and attempt replay
    let resp = dispatch_rpc(
        &state,
        RpcRequest::new("offline_queue.retry_now", json!({ "mutation_id": item.id })),
    )
    .await;
    assert!(resp.error.is_none());

    // Replay attempted and failed (account missing) -> rescheduled out of stuck 'retrying'
    // with incremented attempts count.
    let snapshot = state.store.list_offline_mutations().await.unwrap();
    let recovered = snapshot
        .items
        .iter()
        .find(|m| m.id == item.id)
        .expect("item should still be tracked after failed replay");
    assert_ne!(
        recovered.status,
        OfflineMutationStatus::Retrying,
        "lease-expired retrying item must be recovered and replayed"
    );
    assert!(
        recovered.attempts >= 1,
        "recovered item should have recorded a new replay attempt"
    );

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn offline_queue_retry_now_overflow_serializes_under_lock_and_stops_on_shutdown() {
    let (state, dir) = build_state_unseeded(false).await;
    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    // Enqueue 5 overflow items directly to test lock serialization and shutdown cancellation
    let mut overflow_items = Vec::new();
    for idx in 1..=5u32 {
        let item = state
            .store
            .enqueue_offline_mutation(
                EnqueueOfflineMutationInput::new(
                    AccountId::new("work"),
                    MessageId::new(format!("work:INBOX:{}", 800 + idx)),
                    FolderPath::new("INBOX"),
                    MessageUid(800 + idx),
                    format!("Overflow item {idx}"),
                    OfflineMutationPayload::SetFlags {
                        read: Some(true),
                        starred: None,
                    },
                    Some("offline".to_owned()),
                ),
                now - 60,
            )
            .await
            .unwrap()
            .unwrap();
        overflow_items.push(item);
    }

    let overflow_ids: HashSet<String> = overflow_items.iter().map(|m| m.id.clone()).collect();

    // 1. Hold offline_queue_lock and launch overflow replay: it must wait on the lock
    let lock_guard = state.offline_queue_lock.lock().await;
    let handle = spawn_overflow_offline_mutation_replay(Arc::clone(&state), overflow_items.clone());
    tokio::time::sleep(std::time::Duration::from_millis(15)).await;

    let snap_while_locked = state.store.list_offline_mutations().await.unwrap();
    assert!(
        snap_while_locked
            .items
            .iter()
            .filter(|m| overflow_ids.contains(&m.id))
            .all(|m| m.attempts == 0),
        "overflow replay must not run while offline_queue_lock is held"
    );

    // 2. Signal daemon shutdown while lock is still held: overflow task must cancel cleanly
    let _ = state.shutdown_tx.send(true);
    tokio::time::timeout(std::time::Duration::from_secs(1), handle)
        .await
        .expect("overflow replay must exit promptly on daemon shutdown")
        .expect("overflow task should not panic");
    drop(lock_guard);

    let snap_after_shutdown = state.store.list_offline_mutations().await.unwrap();
    assert!(
        snap_after_shutdown
            .items
            .iter()
            .filter(|m| overflow_ids.contains(&m.id))
            .all(|m| m.attempts == 0),
        "cancelled overflow replay must not attempt any items after shutdown"
    );

    // 3. Direct batch replay also stops immediately when shutdown is active
    replay_offline_mutation_batch(&state, overflow_items).await;
    let snap_after_direct = state.store.list_offline_mutations().await.unwrap();
    assert!(
        snap_after_direct
            .items
            .iter()
            .filter(|m| overflow_ids.contains(&m.id))
            .all(|m| m.attempts == 0),
        "replay_offline_mutation_batch must stop immediately when shutdown_tx is true"
    );

    let _ = std::fs::remove_dir_all(&dir);

    // 4. End-to-end: on a live daemon with >20 items, retry_now processes inline + overflow
    let (live_state, live_dir) = build_state_unseeded(false).await;
    let mut live_ids = HashSet::new();
    for idx in 1..=23u32 {
        let item = live_state
            .store
            .enqueue_offline_mutation(
                EnqueueOfflineMutationInput::new(
                    AccountId::new("work"),
                    MessageId::new(format!("work:INBOX:{}", 900 + idx)),
                    FolderPath::new("INBOX"),
                    MessageUid(900 + idx),
                    format!("Batch item {idx}"),
                    OfflineMutationPayload::SetFlags {
                        read: Some(true),
                        starred: None,
                    },
                    Some("offline".to_owned()),
                ),
                now - 60,
            )
            .await
            .unwrap()
            .unwrap();
        live_ids.insert(item.id);
    }
    let resp = dispatch_rpc(
        &live_state,
        RpcRequest::new("offline_queue.retry_now", json!({})),
    )
    .await;
    assert!(resp.error.is_none());

    let deadline = tokio::time::Instant::now() + std::time::Duration::from_secs(2);
    loop {
        let snap = live_state.store.list_offline_mutations().await.unwrap();
        let tracked: Vec<_> = snap
            .items
            .iter()
            .filter(|m| live_ids.contains(&m.id))
            .collect();
        if tracked.len() == 23 && tracked.iter().all(|m| m.attempts >= 1) {
            break;
        }
        assert!(
            tokio::time::Instant::now() < deadline,
            "expected all 23 inline+overflow items to be replayed"
        );
        tokio::time::sleep(std::time::Duration::from_millis(5)).await;
    }

    let _ = std::fs::remove_dir_all(&live_dir);
}

#[tokio::test]
async fn security_policy_rpc_demo_seed_crud_and_message_read_integration() {
    let (state, dir) = build_state(true).await;

    // 1. Demo mode seeds policies and privacy stats
    let list_resp = dispatch_rpc(
        &state,
        RpcRequest::new("security.list_policies", Value::Null),
    )
    .await;
    assert!(list_resp.error.is_none());
    let seeded: Vec<plume_core::DomainTrustPolicy> =
        serde_json::from_value(list_resp.result.unwrap()).unwrap();
    assert!(seeded.len() >= 3);
    assert!(
        seeded
            .iter()
            .any(|p| p.domain == "stripe.com" && p.level == plume_core::DomainTrustLevel::Trusted)
    );

    let stats_resp = dispatch_rpc(
        &state,
        RpcRequest::new("security.privacy_stats", json!({ "top_limit": 5 })),
    )
    .await;
    assert!(stats_resp.error.is_none());
    let stats: plume_core::PrivacyShieldStats =
        serde_json::from_value(stats_resp.result.unwrap()).unwrap();
    assert!(stats.total_trackers_blocked > 0);
    assert!(stats.messages_scanned > 0);
    assert!(!stats.top_tracker_hosts.is_empty());

    // 2. Reject invalid domain via RPC
    let bad_resp = dispatch_rpc(
        &state,
        RpcRequest::new(
            "security.upsert_policy",
            json!({ "domain": "*.bad.com", "level": "blocked" }),
        ),
    )
    .await;
    assert_eq!(bad_resp.error.unwrap().code, ERR_INVALID_PARAMS);

    // 3. Upsert policy for a demo sender domain and verify messages.read reflects it immediately
    let upsert_resp = dispatch_rpc(
        &state,
        RpcRequest::new(
            "security.upsert_policy",
            json!({
                "domain": "github.com",
                "level": "blocked",
                "note": "Temporary test block"
            }),
        ),
    )
    .await;
    assert!(upsert_resp.error.is_none());

    let messages_resp = dispatch_rpc(
        &state,
        RpcRequest::new("messages.list", json!({ "limit": 30 })),
    )
    .await;
    let msgs: Vec<MessageSummary> = serde_json::from_value(messages_resp.result.unwrap()).unwrap();
    if let Some(gh_msg) = msgs
        .iter()
        .find(|m| m.from.address.to_ascii_lowercase().ends_with("@github.com"))
    {
        let read_resp = dispatch_rpc(
            &state,
            RpcRequest::new("messages.read", json!({ "message_id": gh_msg.id })),
        )
        .await;
        let detail: plume_core::MessageDetail =
            serde_json::from_value(read_resp.result.unwrap()).unwrap();
        assert_eq!(
            detail.security.applied_policy,
            Some(plume_core::DomainTrustLevel::Blocked)
        );
        assert_eq!(
            detail.security.risk_level,
            plume_core::SecurityRiskLevel::High
        );
    }

    // 4. Delete policy via RPC
    let del_resp = dispatch_rpc(
        &state,
        RpcRequest::new("security.delete_policy", json!({ "domain": "github.com" })),
    )
    .await;
    assert_eq!(del_resp.result.unwrap()["deleted"], true);

    let _ = std::fs::remove_dir_all(&dir);
}
