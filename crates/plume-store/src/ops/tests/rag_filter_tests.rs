use super::{make_attachment_msg, personal_account, sample_account};
use crate::*;
use plume_core::*;

fn make_pdf_att(part_id: &str, filename: &str) -> AttachmentMeta {
    AttachmentMeta {
        part_id: part_id.to_owned(),
        filename: filename.to_owned(),
        content_type: "application/pdf".to_owned(),
        size_bytes: 4096,
        is_inline: false,
        content_id: None,
    }
}

#[tokio::test]
async fn rag_filter_since_ts_sender_vip_and_attachment_work_across_fts_and_fallback() {
    let store = Store::open_in_memory().unwrap();
    let now_ts = 1_750_000_000i64;
    store.upsert_account(sample_account()).await.unwrap();
    store.upsert_account(personal_account()).await.unwrap();

    // Mark Alice as VIP, Carol explicitly non-VIP (is_vip = false)
    store
        .set_sender_vip("Alice@Acme.com".to_owned(), true, now_ts)
        .await
        .unwrap();
    store
        .set_sender_vip("carol@acme.com".to_owned(), false, now_ts)
        .await
        .unwrap();

    // 1. Recent VIP with attachment (Work account)
    let mut m_recent_vip_att = make_attachment_msg(
        "work:INBOX:1",
        "work",
        "INBOX",
        1,
        "Q4 Roadmap & Invoice",
        Some("Alice Chen"),
        "alice@acme.com",
        now_ts - 3600,
        false,
        vec![make_pdf_att("1.1", "roadmap.pdf")],
    );
    m_recent_vip_att.text_body = "Please review the attached roadmap invoice.".to_owned();
    store.upsert_message(m_recent_vip_att).await.unwrap();

    // 2. Recent VIP without attachment (Work account)
    let mut m_recent_vip_no_att = make_attachment_msg(
        "work:INBOX:2",
        "work",
        "INBOX",
        2,
        "Q4 Roadmap sync",
        Some("Alice Chen"),
        "alice@acme.com",
        now_ts - 1800,
        false,
        vec![],
    );
    m_recent_vip_no_att.text_body = "Quick sync on the roadmap.".to_owned();
    store.upsert_message(m_recent_vip_no_att).await.unwrap();

    // 3. Stale VIP with attachment (outside 24h window)
    let mut m_old_vip_att = make_attachment_msg(
        "work:INBOX:3",
        "work",
        "INBOX",
        3,
        "Old Q1 Roadmap Invoice",
        Some("Alice Chen"),
        "alice@acme.com",
        now_ts - 72 * 3600,
        false,
        vec![make_pdf_att("3.1", "old_roadmap.pdf")],
    );
    m_old_vip_att.text_body = "Old roadmap invoice from last quarter.".to_owned();
    store.upsert_message(m_old_vip_att).await.unwrap();

    // 4. Recent non-VIP with attachment (Carol, explicitly is_vip = false)
    let mut m_carol_att = make_attachment_msg(
        "work:INBOX:4",
        "work",
        "INBOX",
        4,
        "Vendor Invoice #88",
        Some("Carol 100% Ops"),
        "carol@acme.com",
        now_ts - 7200,
        false,
        vec![make_pdf_att("4.1", "vendor_88.pdf")],
    );
    m_carol_att.text_body = "Vendor invoice attached for roadmap tooling.".to_owned();
    store.upsert_message(m_carol_att).await.unwrap();

    // 5. Personal account VIP-less message with attachment
    let mut m_personal = make_attachment_msg(
        "personal:INBOX:5",
        "personal",
        "INBOX",
        5,
        "Personal Roadmap Receipt",
        Some("Alice Chen"),
        "alice@acme.com",
        now_ts - 900,
        false,
        vec![make_pdf_att("5.1", "personal.pdf")],
    );
    m_personal.text_body = "Personal roadmap receipt.".to_owned();
    store.upsert_message(m_personal).await.unwrap();

    let cutoff_24h = now_ts - 24 * 3600;

    // A. since_ts cutoff excludes m_old_vip_att on FTS5 hit
    let res_since = store
        .retrieve_inbox_rag_context_filtered(
            "roadmap".to_owned(),
            RagRetrievalFilter {
                account_id: Some(AccountId::new("work")),
                since_ts: Some(cutoff_24h),
                ..Default::default()
            },
            10,
        )
        .await
        .unwrap();
    let ids_since: Vec<&str> = res_since.iter().map(|c| c.message_id.as_str()).collect();
    assert!(!ids_since.contains(&"work:INBOX:3"));
    assert!(ids_since.contains(&"work:INBOX:1"));
    assert!(ids_since.contains(&"work:INBOX:2"));
    assert!(ids_since.contains(&"work:INBOX:4"));

    // B. Boundary check: since_ts == exact date_ts is included, since_ts == date_ts + 1 is excluded
    let exact_hit = store
        .retrieve_inbox_rag_context_filtered(
            "Old Q1 Roadmap".to_owned(),
            RagRetrievalFilter {
                account_id: Some(AccountId::new("work")),
                since_ts: Some(now_ts - 72 * 3600),
                sender: Some("alice@acme.com".to_owned()),
                ..Default::default()
            },
            10,
        )
        .await
        .unwrap();
    assert!(
        exact_hit
            .iter()
            .any(|c| c.message_id == MessageId::new("work:INBOX:3"))
    );
    let after_cutoff = store
        .retrieve_inbox_rag_context_filtered(
            "zzznohit".to_owned(),
            RagRetrievalFilter {
                since_ts: Some(now_ts + 1),
                ..Default::default()
            },
            10,
        )
        .await
        .unwrap();
    assert!(
        after_cutoff.is_empty(),
        "recency fallback must return empty when since_ts excludes all messages"
    );

    // C. Case-insensitive sender match against both from_addr and from_name, with LIKE escaping
    let by_addr = store
        .retrieve_inbox_rag_context_filtered(
            "roadmap".to_owned(),
            RagRetrievalFilter {
                sender: Some("  ALICE@ACME.COM ".to_owned()),
                since_ts: Some(cutoff_24h),
                account_id: Some(AccountId::new("work")),
                ..Default::default()
            },
            10,
        )
        .await
        .unwrap();
    assert_eq!(by_addr.len(), 2);
    assert!(by_addr.iter().all(|c| c.sender_addr == "alice@acme.com"));

    // Wildcard '%' in sender must be escaped (matches "Carol 100% Ops", NOT "Alice Chen")
    let by_escaped_percent = store
        .retrieve_inbox_rag_context_filtered(
            "zzznohitfallback".to_owned(),
            RagRetrievalFilter {
                sender: Some("100%".to_owned()),
                ..Default::default()
            },
            10,
        )
        .await
        .unwrap();
    assert_eq!(by_escaped_percent.len(), 1);
    assert_eq!(
        by_escaped_percent[0].message_id,
        MessageId::new("work:INBOX:4")
    );

    // Wildcard '%' alone must NOT match arbitrary senders
    let pure_percent = store
        .retrieve_inbox_rag_context_filtered(
            "roadmap".to_owned(),
            RagRetrievalFilter {
                sender: Some("%".to_owned()),
                ..Default::default()
            },
            10,
        )
        .await
        .unwrap();
    assert_eq!(pure_percent.len(), 1);
    assert_eq!(pure_percent[0].message_id, MessageId::new("work:INBOX:4"));

    // D. vip_only excludes Carol (is_vip = false) and unknown senders
    let vip_only = store
        .retrieve_inbox_rag_context_filtered(
            "invoice".to_owned(),
            RagRetrievalFilter {
                account_id: Some(AccountId::new("work")),
                since_ts: Some(cutoff_24h),
                vip_only: true,
                ..Default::default()
            },
            10,
        )
        .await
        .unwrap();
    assert_eq!(vip_only.len(), 1);
    assert_eq!(vip_only[0].message_id, MessageId::new("work:INBOX:1"));

    // E. has_attachment excludes messages without attachments across both FTS and fallback
    let att_only = store
        .retrieve_inbox_rag_context_filtered(
            "zzznohitfallback".to_owned(),
            RagRetrievalFilter {
                account_id: Some(AccountId::new("work")),
                sender: Some("Alice Chen".to_owned()),
                since_ts: Some(cutoff_24h),
                has_attachment: true,
                vip_only: true,
            },
            10,
        )
        .await
        .unwrap();
    assert_eq!(att_only.len(), 1);
    assert_eq!(att_only[0].message_id, MessageId::new("work:INBOX:1"));

    // F. Combined impossible filter returns empty on BOTH FTS hit and fallback paths
    let empty_fts = store
        .retrieve_inbox_rag_context_filtered(
            "Vendor Invoice".to_owned(),
            RagRetrievalFilter {
                sender: Some("carol@acme.com".to_owned()),
                vip_only: true,
                ..Default::default()
            },
            10,
        )
        .await
        .unwrap();
    assert!(empty_fts.is_empty());
}

#[tokio::test]
async fn rag_filter_prefilters_fts_hits_so_out_of_window_spam_cannot_crowd_out_match() {
    let store = Store::open_in_memory().unwrap();
    let now_ts = 1_750_000_000i64;
    store.upsert_account(sample_account()).await.unwrap();

    // Insert 85 stale messages (> LIMIT 80 in collect_fts_hits_for_keywords)
    for i in 0..85u32 {
        let mut stale = make_attachment_msg(
            &format!("work:INBOX:{}", 100 + i),
            "work",
            "INBOX",
            100 + i,
            "QuarterlyAudit stale report",
            Some("Archive Bot"),
            "bot@acme.com",
            now_ts - 100 * 3600 - i64::from(i),
            false,
            vec![],
        );
        stale.text_body = "QuarterlyAudit stale historical copy".to_owned();
        store.upsert_message(stale).await.unwrap();
    }

    let mut fresh = make_attachment_msg(
        "work:INBOX:999",
        "work",
        "INBOX",
        999,
        "QuarterlyAudit fresh signoff",
        Some("Alice"),
        "alice@acme.com",
        now_ts - 600,
        false,
        vec![make_pdf_att("9.1", "audit.pdf")],
    );
    fresh.text_body = "QuarterlyAudit fresh copy inside 24h window".to_owned();
    store.upsert_message(fresh).await.unwrap();

    let res = store
        .retrieve_inbox_rag_context_filtered(
            "QuarterlyAudit".to_owned(),
            RagRetrievalFilter {
                since_ts: Some(now_ts - 24 * 3600),
                ..Default::default()
            },
            5,
        )
        .await
        .unwrap();
    assert_eq!(res.len(), 1);
    assert_eq!(res[0].message_id, MessageId::new("work:INBOX:999"));
}
