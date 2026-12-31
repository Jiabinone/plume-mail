use super::{make_attachment_msg, personal_account, sample_account};
use crate::ops::*;
use crate::*;
use plume_core::*;

fn make_pdf_att(part_id: &str, filename: &str) -> AttachmentMeta {
    AttachmentMeta {
        part_id: part_id.to_owned(),
        filename: filename.to_owned(),
        content_type: "application/pdf".to_owned(),
        size_bytes: 12_345,
        is_inline: false,
        content_id: None,
    }
}

#[tokio::test]
async fn briefing_and_rag_collect_candidates_excludes_trash_drafts_junk_dedups_and_orders() {
    let store = Store::open_in_memory().unwrap();
    let now_ts = 1_740_300_000i64;
    let acct = sample_account();
    let work = acct.id.clone();
    store.upsert_account(acct).await.unwrap();
    store
        .upsert_folders(
            work.clone(),
            vec![
                FolderInfo {
                    account_id: work.clone(),
                    path: FolderPath::new("INBOX"),
                    display_name: "Inbox".to_owned(),
                    special_use: SpecialUse::Inbox,
                    unread_count: 0,
                    total_count: 0,
                },
                FolderInfo {
                    account_id: work.clone(),
                    path: FolderPath::new("CustomJunk"),
                    display_name: "Custom Junk".to_owned(),
                    special_use: SpecialUse::Junk,
                    unread_count: 0,
                    total_count: 0,
                },
                FolderInfo {
                    account_id: work.clone(),
                    path: FolderPath::new("[Gmail]/Trash"),
                    display_name: "Trash".to_owned(),
                    special_use: SpecialUse::Trash,
                    unread_count: 0,
                    total_count: 0,
                },
            ],
        )
        .await
        .unwrap();

    // 1. Old needs_reply message (outside 24h window, still MUST be included & ranked first)
    let mut urgent = make_attachment_msg(
        "work:INBOX:1",
        "work",
        "INBOX",
        1,
        "Need Q2 sign-off",
        Some("Alice"),
        "alice@work.io",
        now_ts - 72 * 3600,
        false,
        vec![make_pdf_att("1.1", "q2_plan.pdf")],
    );
    urgent.needs_reply = true;
    urgent.text_body = "x".repeat(650); // verify excerpt is bounded <= 500 chars
    store.upsert_message(urgent).await.unwrap();

    // 2. Due follow-up message (outside 24h window, included & ranked after needs_reply)
    let mut due_fu = make_attachment_msg(
        "work:INBOX:2",
        "work",
        "INBOX",
        2,
        "Follow up with legal",
        Some("Bob"),
        "bob@work.io",
        now_ts - 48 * 3600,
        false,
        vec![],
    );
    due_fu.follow_up_at_ts = Some(now_ts - 3600);
    due_fu.is_read = true;
    store.upsert_message(due_fu).await.unwrap();

    // 3. Recent unread message with multi-folder duplicate in All Mail
    let mut recent_inbox = make_attachment_msg(
        "work:INBOX:3",
        "work",
        "INBOX",
        3,
        "Stripe Invoice #4092",
        Some("Stripe"),
        "billing@stripe.com",
        now_ts - 3600,
        false,
        vec![make_pdf_att("3.1", "stripe_inv_4092.pdf")],
    );
    recent_inbox.message_id_header = Some("<dup-brief@stripe.com>".to_owned());
    let mut recent_all = make_attachment_msg(
        "work:[Gmail]/All Mail:30",
        "work",
        "[Gmail]/All Mail",
        30,
        "Stripe Invoice #4092",
        Some("Stripe"),
        "billing@stripe.com",
        now_ts - 3600,
        false,
        vec![make_pdf_att("3.1", "stripe_inv_4092.pdf")],
    );
    recent_all.message_id_header = Some("<dup-brief@stripe.com>".to_owned());
    store.upsert_message(recent_all).await.unwrap();
    store.upsert_message(recent_inbox).await.unwrap();

    // 4. Old read message with no flags -> outside 24h window -> MUST be excluded
    let mut old_plain = make_attachment_msg(
        "work:INBOX:4",
        "work",
        "INBOX",
        4,
        "Old newsletter",
        Some("News"),
        "news@example.com",
        now_ts - 100 * 3600,
        false,
        vec![],
    );
    old_plain.is_read = true;
    store.upsert_message(old_plain).await.unwrap();

    // 5. Draft, Junk, localized Trash, and trashed sibling -> ALL MUST be excluded
    let draft = make_attachment_msg(
        "work:INBOX:5",
        "work",
        "INBOX",
        5,
        "Unfinished draft",
        Some("Me"),
        "me@work.io",
        now_ts - 60,
        true,
        vec![],
    );
    let junk = make_attachment_msg(
        "work:CustomJunk:6",
        "work",
        "CustomJunk",
        6,
        "Spam offer",
        Some("Spammer"),
        "spam@bad.example",
        now_ts - 60,
        false,
        vec![],
    );
    let zh_junk = make_attachment_msg(
        "work:垃圾邮件:7",
        "work",
        "垃圾邮件",
        7,
        "广告推广",
        Some("Promo"),
        "promo@bad.example",
        now_ts - 60,
        false,
        vec![],
    );
    let mut trashed_all = make_attachment_msg(
        "work:[Gmail]/All Mail:8",
        "work",
        "[Gmail]/All Mail",
        8,
        "Trashed copy",
        Some("Shop"),
        "shop@example.com",
        now_ts - 60,
        false,
        vec![],
    );
    trashed_all.message_id_header = Some("<trashed-brief@example.com>".to_owned());
    let mut trashed_bin = make_attachment_msg(
        "work:[Gmail]/Trash:9",
        "work",
        "[Gmail]/Trash",
        9,
        "Trashed copy",
        Some("Shop"),
        "shop@example.com",
        now_ts - 60,
        false,
        vec![],
    );
    trashed_bin.message_id_header = Some("<trashed-brief@example.com>".to_owned());

    for msg in [draft, junk, zh_junk, trashed_all, trashed_bin] {
        store.upsert_message(msg).await.unwrap();
    }

    let candidates = store
        .collect_briefing_candidates(24, now_ts, 20)
        .await
        .unwrap();

    assert_eq!(candidates.len(), 3, "got {candidates:?}");
    assert_eq!(candidates[0].message_id, MessageId::new("work:INBOX:1"));
    assert!(candidates[0].excerpt.chars().count() <= 500);
    assert_eq!(candidates[0].attachment_names, vec!["q2_plan.pdf"]);
    assert_eq!(candidates[1].message_id, MessageId::new("work:INBOX:2"));
    assert_eq!(candidates[2].message_id, MessageId::new("work:INBOX:3"));
    assert_eq!(candidates[2].attachment_names, vec!["stripe_inv_4092.pdf"]);
}

#[tokio::test]
async fn briefing_and_rag_retrieve_context_handles_fts5_cjk_attachments_intents_and_fallback() {
    let store = Store::open_in_memory().unwrap();
    let now_ts = 1_740_300_000i64;
    store.upsert_account(sample_account()).await.unwrap();

    // 1. Chinese sender + PDF attachment
    let mut lin_msg = make_attachment_msg(
        "work:INBOX:101",
        "work",
        "INBOX",
        101,
        "Q2 产品路线图更新",
        Some("林知遥"),
        "lin@studio.cn",
        now_ts - 1800,
        false,
        vec![make_pdf_att("1.1", "Q2_产品报价单.pdf")],
    );
    lin_msg.text_body = "你好，附件是最新版本的季度产品报价单，请查收。".to_owned();
    store.upsert_message(lin_msg).await.unwrap();

    // 2. Billing / 2-char CJK invoice email
    let mut inv_msg = make_attachment_msg(
        "work:INBOX:102",
        "work",
        "INBOX",
        102,
        "二月云服务发票已开具",
        Some("Cloud Billing"),
        "billing@cloud.cn",
        now_ts - 3600,
        false,
        vec![make_pdf_att("2.1", "feb_invoice_2026.pdf")],
    );
    inv_msg.text_body = "您的电子发票金额为 1280 元，请下载附件。".to_owned();
    store.upsert_message(inv_msg).await.unwrap();

    // 3. Needs-reply English email
    let mut reply_msg = make_attachment_msg(
        "work:INBOX:103",
        "work",
        "INBOX",
        103,
        "Can we confirm Friday's architecture review?",
        Some("Marcus"),
        "marcus@partner.io",
        now_ts - 7200,
        false,
        vec![],
    );
    reply_msg.needs_reply = true;
    reply_msg.text_body = "Let me know if 2pm works for you.".to_owned();
    store.upsert_message(reply_msg).await.unwrap();

    // 4. Trashed copy mentioning 林知遥 -> MUST NOT be returned
    let trashed_lin = make_attachment_msg(
        "work:已删除邮件:104",
        "work",
        "已删除邮件",
        104,
        "林知遥旧附件",
        Some("林知遥"),
        "lin@studio.cn",
        now_ts - 60,
        false,
        vec![make_pdf_att("4.1", "old_deleted.pdf")],
    );
    store.upsert_message(trashed_lin).await.unwrap();

    // Query A: Chinese entity + attachment intent
    let res_lin = store
        .retrieve_inbox_rag_context("林知遥发了什么附件？".to_owned(), None, 5)
        .await
        .unwrap();
    assert!(!res_lin.is_empty());
    assert_eq!(res_lin[0].message_id, MessageId::new("work:INBOX:101"));
    assert!(
        res_lin
            .iter()
            .all(|c| c.message_id != MessageId::new("work:已删除邮件:104"))
    );

    // Query B: 2-char CJK billing query ("发票")
    let res_inv = store
        .retrieve_inbox_rag_context("最近有哪些发票？".to_owned(), None, 5)
        .await
        .unwrap();
    assert!(!res_inv.is_empty());
    assert_eq!(res_inv[0].message_id, MessageId::new("work:INBOX:102"));

    // Query C: Attachment filename match ("feb_invoice_2026")
    let res_att = store
        .retrieve_inbox_rag_context("Where is feb_invoice_2026?".to_owned(), None, 5)
        .await
        .unwrap();
    assert!(!res_att.is_empty());
    assert_eq!(res_att[0].message_id, MessageId::new("work:INBOX:102"));

    // Query D: Reply intent boost
    let res_reply = store
        .retrieve_inbox_rag_context("What emails need a reply?".to_owned(), None, 5)
        .await
        .unwrap();
    assert!(!res_reply.is_empty());
    assert_eq!(res_reply[0].message_id, MessageId::new("work:INBOX:103"));

    // Query E: Broad / zero-keyword-hit fallback returns recent non-trash emails (<= 8)
    let res_fallback = store
        .retrieve_inbox_rag_context("zzzznonexistenttoken999".to_owned(), None, 10)
        .await
        .unwrap();
    assert_eq!(res_fallback.len(), 3);
    assert_eq!(res_fallback[0].message_id, MessageId::new("work:INBOX:101"));

    // Query F: Account filter isolates results to the requested account
    store.upsert_account(personal_account()).await.unwrap();
    let personal_msg = make_attachment_msg(
        "personal:INBOX:201",
        "personal",
        "INBOX",
        201,
        "林知遥私人聚餐",
        Some("林知遥"),
        "lin@personal.cn",
        now_ts - 300,
        false,
        vec![],
    );
    store.upsert_message(personal_msg).await.unwrap();

    let res_personal = store
        .retrieve_inbox_rag_context("林知遥".to_owned(), Some(AccountId::new("personal")), 5)
        .await
        .unwrap();
    assert_eq!(res_personal.len(), 1);
    assert_eq!(
        res_personal[0].message_id,
        MessageId::new("personal:INBOX:201")
    );
}

#[tokio::test]
async fn retrieve_inbox_rag_context_isolates_entity_queries_expands_billing_and_prefilters_fts() {
    let store = Store::open_in_memory().unwrap();
    let now_ts = 1_740_300_000i64;
    store.upsert_account(sample_account()).await.unwrap();

    // 1. 林知遥 emails (both with attachments)
    let mut lin_1 = make_attachment_msg(
        "work:INBOX:201",
        "work",
        "INBOX",
        201,
        "Re: Plume macOS 原生客户端视觉与交互定稿评审",
        Some("林知遥"),
        "zhiyao.lin@studio.example.com",
        now_ts - 900,
        false,
        vec![make_pdf_att("1.1", "Plume-HIG-Checklist.txt")],
    );
    lin_1.needs_reply = true;
    lin_1.text_body = "附件是更新后的图标规范与快捷键对照表。".to_owned();
    store.upsert_message(lin_1).await.unwrap();

    let mut lin_2 = make_attachment_msg(
        "work:INBOX:200",
        "work",
        "INBOX",
        200,
        "Plume macOS 原生客户端视觉与交互定稿评审",
        Some("林知遥"),
        "zhiyao.lin@studio.example.com",
        now_ts - 14_400,
        false,
        vec![make_pdf_att("1.2", "Plume-Icon-Preview.png")],
    );
    lin_2.is_read = true;
    lin_2.text_body = "我整理了首版 macOS SwiftUI 界面走查清单。".to_owned();
    store.upsert_message(lin_2).await.unwrap();

    // 2. Unrelated Stripe receipt with PDF attachment
    let mut stripe = make_attachment_msg(
        "work:INBOX:110",
        "work",
        "INBOX",
        110,
        "Your Stripe receipt for December 2026",
        Some("Stripe Billing"),
        "billing@stripe.com",
        now_ts - 3_900,
        false,
        vec![make_pdf_att("2.1", "Stripe-Receipt-2026-12.pdf")],
    );
    stripe.is_read = true;
    stripe.text_body = "Thank you for your payment of $49.00.".to_owned();
    store.upsert_message(stripe).await.unwrap();

    // 3. Unrelated CloudOps renewal quote (no 'invoice'/'bill' in subject, only 'Renewal Quote' + billing sender + invoice PDF)
    let mut cloudops = make_attachment_msg(
        "work:INBOX:203",
        "work",
        "INBOX",
        203,
        "Q1 Cloud Infrastructure Renewal Quote",
        Some("CloudOps Billing"),
        "billing@cloudops.io",
        now_ts - 86_400,
        false,
        vec![make_pdf_att("3.1", "CloudOps-Q1-Invoice-2026.pdf")],
    );
    cloudops.is_read = true;
    cloudops.text_body = "Please review the attached Q1 renewal quote before Friday.".to_owned();
    store.upsert_message(cloudops).await.unwrap();

    // A. Entity + attachment intent MUST NOT be polluted by unrelated attachment emails
    let res_lin = store
        .retrieve_inbox_rag_context("林知遥发了什么附件？".to_owned(), None, 10)
        .await
        .unwrap();
    let lin_ids: Vec<&str> = res_lin.iter().map(|c| c.message_id.as_str()).collect();
    assert_eq!(
        lin_ids,
        vec!["work:INBOX:201", "work:INBOX:200"],
        "entity query must NOT be diluted by Stripe/CloudOps attachment emails, got: {lin_ids:?}"
    );

    // B. Billing intent query ("最近有哪些发票或账单？") MUST find BOTH Stripe and CloudOps
    let res_bills = store
        .retrieve_inbox_rag_context("最近有哪些发票或账单？".to_owned(), None, 10)
        .await
        .unwrap();
    let bill_ids: Vec<&str> = res_bills.iter().map(|c| c.message_id.as_str()).collect();
    assert!(
        bill_ids.contains(&"work:INBOX:110") && bill_ids.contains(&"work:INBOX:203"),
        "expected both Stripe (110) and CloudOps (203) for billing query, got: {bill_ids:?}"
    );
    assert!(
        !bill_ids.contains(&"work:INBOX:201") && !bill_ids.contains(&"work:INBOX:200"),
        "non-billing emails must not appear in billing query, got: {bill_ids:?}"
    );

    // C. FTS5 pre-filter: 65 trashed messages matching a keyword must not crowd out a visible inbox match
    for i in 0..65u32 {
        let mut trash_msg = make_attachment_msg(
            &format!("work:Trash:{}", 500 + i),
            "work",
            "Trash",
            500 + i,
            "ProjectOrion archived thread",
            Some("Old Bot"),
            "bot@example.com",
            now_ts - 10 - i as i64,
            false,
            vec![],
        );
        trash_msg.text_body = "ProjectOrion noisy trashed copy".to_owned();
        store.upsert_message(trash_msg).await.unwrap();
    }
    let mut live_orion = make_attachment_msg(
        "work:INBOX:900",
        "work",
        "INBOX",
        900,
        "ProjectOrion final signoff",
        Some("Alice"),
        "alice@example.com",
        now_ts - 500_000,
        false,
        vec![],
    );
    live_orion.text_body = "ProjectOrion live visible message".to_owned();
    store.upsert_message(live_orion).await.unwrap();

    let res_orion = store
        .retrieve_inbox_rag_context("ProjectOrion".to_owned(), None, 5)
        .await
        .unwrap();
    assert_eq!(res_orion.len(), 1);
    assert_eq!(res_orion[0].message_id, MessageId::new("work:INBOX:900"));
}
