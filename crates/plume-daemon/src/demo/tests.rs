use super::fixtures::seed_demo_security_policies_and_stats_if_empty;
use super::*;
use plume_core::MessageId;
use plume_store::Store;

#[tokio::test]
async fn seed_demo_security_policies_and_stats_persists_without_swallowing_errors() {
    let store = Store::open_in_memory().expect("open in-memory store");
    let now = 1_767_000_000;
    seed_demo_security_policies_and_stats_if_empty(&store, now)
        .await
        .expect("seed demo security policies and tracker stats");

    let policies = store
        .list_domain_policies(None)
        .await
        .expect("list seeded policies");
    assert_eq!(policies.len(), 3);

    let stats = store
        .get_privacy_shield_stats(5)
        .await
        .expect("get privacy shield stats");
    assert_eq!(stats.messages_scanned, 7);
    assert_eq!(stats.messages_with_trackers, 5);
    assert_eq!(stats.total_trackers_blocked, 14);

    // Idempotent when already seeded
    seed_demo_security_policies_and_stats_if_empty(&store, now + 60)
        .await
        .expect("idempotent second seed");
    assert_eq!(store.list_domain_policies(None).await.unwrap().len(), 3);
}

#[tokio::test]
async fn demo_seed_referential_integrity_and_structured_entity_coverage() {
    let store = Store::open_in_memory().expect("open in-memory store");
    seed_demo_data(&store)
        .await
        .expect("seed full demo dataset");

    // 1. Every offline queue item references an existing seeded message
    let queue = store.list_offline_mutations().await.unwrap();
    assert!(queue.total_count >= 2);
    for item in &queue.items {
        assert!(
            store
                .get_message_summary(item.message_id.clone())
                .await
                .is_ok(),
            "offline queue item {} references dangling message_id {}",
            item.id,
            item.message_id
        );
    }

    // 2. Every seeded message_tracker_stats message_id exists in messages
    for expected_stat_id in [
        "gmail:INBOX:106",
        "gmail:INBOX:107",
        "gmail:INBOX:108",
        "gmail:INBOX:109",
        "gmail:INBOX:102",
        "gmail:INBOX:110",
        "work:INBOX:201",
    ] {
        assert!(
            store
                .get_message_summary(MessageId::new(expected_stat_id))
                .await
                .is_ok(),
            "tracker stats message_id {expected_stat_id} must exist in demo messages"
        );
    }

    // 3. Bill (Stripe receipt), Parcel (Apple Studio Display / SF Express), and Travel (ANA NH860) exist
    let bill = store
        .get_message_detail(MessageId::new("gmail:INBOX:110"), false, false)
        .await
        .expect("bill demo message must exist");
    assert!(bill.text_body.contains("$49.00"));

    let parcel = store
        .get_message_detail(MessageId::new("icloud:INBOX:302"), false, false)
        .await
        .expect("parcel demo message icloud:INBOX:302 must exist");
    assert!(parcel.text_body.contains("SF1482903371625"));

    let travel = store
        .get_message_detail(MessageId::new("icloud:INBOX:303"), false, false)
        .await
        .expect("travel demo message icloud:INBOX:303 must exist");
    assert!(travel.text_body.contains("NH860") && travel.text_body.contains("PL9K4M"));

    // 4. Demo account protocols match sync_activity badges (and AccountProtocol is Hash)
    let accts = store.list_account_configs().await.unwrap();
    let proto_map: std::collections::HashMap<_, _> =
        accts.iter().map(|a| (a.id.as_str(), a.protocol)).collect();
    assert_eq!(proto_map.get("gmail"), Some(&AccountProtocol::GmailApi));
    assert_eq!(
        proto_map.get("work"),
        Some(&AccountProtocol::MicrosoftGraph)
    );
    assert_eq!(proto_map.get("icloud"), Some(&AccountProtocol::ImapSmtp));
    let distinct_protocols: std::collections::HashSet<_> =
        accts.iter().map(|a| a.protocol).collect();
    assert_eq!(distinct_protocols.len(), 3);

    // 5. Demo drafts contain no developer jargon
    let drafts = store
        .list_messages(plume_store::ListMessagesQuery {
            smart_folder: Some(plume_core::SmartFolder::Drafts),
            account_id: None,
            folder: None,
            unread_only: false,
            sender: None,
            category_filter: None,
            label_id: None,
            limit: 50,
            offset: 0,
        })
        .await
        .unwrap();
    for draft in drafts {
        let detail = store
            .get_message_detail(draft.id, false, false)
            .await
            .unwrap();
        assert!(!detail.text_body.contains("TODO:"));
        assert!(!detail.text_body.contains("Rust Actor"));
        assert!(!detail.text_body.contains("Rust WAL"));
    }
}
