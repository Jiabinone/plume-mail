use super::*;

fn sample_candidate(
    id: &str,
    sender_name: &str,
    subject: &str,
    snippet: &str,
    date_ts: i64,
) -> RagEmailCandidate {
    RagEmailCandidate {
        message_id: MessageId::new(id),
        account_id: AccountId::new("work"),
        sender_name: sender_name.to_owned(),
        sender_addr: "sender@example.com".to_owned(),
        subject: subject.to_owned(),
        snippet: snippet.to_owned(),
        excerpt: snippet.to_owned(),
        date_ts,
        is_read: false,
        is_starred: false,
        needs_reply: false,
        has_attachments: false,
        attachment_names: Vec::new(),
        snooze_until_ts: None,
        follow_up_at_ts: None,
        category: MailCategory::Primary,
    }
}

#[test]
fn json_contract_roundtrip_and_defaults() {
    let raw_json = r#"{
        "headline": "2 urgent replies waiting",
        "generated_at_ts": 1740300000,
        "window_hours": 24,
        "analyzed_count": 5,
        "sections": [
            {
                "kind": "urgent_replies",
                "title": "Urgent Replies",
                "items": [
                    {
                        "message_id": "work:INBOX:1",
                        "sender_name": "Alice",
                        "subject": "Q2 Plan",
                        "summary": "Needs sign-off today"
                    }
                ]
            },
            {
                "kind": "bills_and_deliveries",
                "title": "Bills & Deliveries"
            }
        ]
    }"#;
    let parsed: AiDailyBriefingResult = serde_json::from_str(raw_json).unwrap();
    assert_eq!(parsed.sections.len(), 2);
    assert_eq!(parsed.sections[0].kind, BriefingSectionKind::UrgentReplies);
    assert_eq!(parsed.sections[0].items[0].urgency, BriefingUrgency::Normal);
    assert_eq!(parsed.sections[0].items[0].date_ts, 0);
    assert!(!parsed.sections[0].items[0].is_read);
    assert!(!parsed.sections[0].items[0].is_starred);
    assert!(!parsed.sections[0].items[0].is_snoozed);
    assert!(!parsed.sections[0].items[0].is_archived);
    assert_eq!(
        parsed.sections[1].kind,
        BriefingSectionKind::BillsAndDeliveries
    );
    assert!(parsed.sections[1].items.is_empty());

    let ask_json = r#"{"answer":"Here is the invoice.","retrieved_count":3}"#;
    let ask: AiAskInboxResult = serde_json::from_str(ask_json).unwrap();
    assert!(ask.citations.is_empty());
    assert_eq!(ask.retrieved_count, 3);
}

#[test]
fn extract_rag_keywords_handles_chinese_questions_and_entities() {
    let kw = extract_rag_keywords("请问林知遥最近发了什么附件？");
    assert!(
        kw.iter().any(|k| k == "林知遥"),
        "expected '林知遥' in {kw:?}"
    );
    assert!(kw.iter().any(|k| k == "附件"), "expected '附件' in {kw:?}");
    assert!(
        !kw.iter().any(|k| k == "请问" || k == "最近" || k == "什么"),
        "filler particles should be stripped: {kw:?}"
    );

    let kw_bills = extract_rag_keywords("帮我查一下邮箱里面有哪些发票和账单的邮件吗");
    assert!(kw_bills.iter().any(|k| k == "发票"), "got {kw_bills:?}");
    assert!(kw_bills.iter().any(|k| k == "账单"), "got {kw_bills:?}");
}

#[test]
fn extract_rag_keywords_preserves_word_forming_cjk_chars_and_splits_conjunctions() {
    let kw_followup = extract_rag_keywords("有哪些需要跟进的邮件？");
    assert!(
        kw_followup.iter().any(|k| k == "跟进"),
        "expected '跟进' preserved in {kw_followup:?}"
    );

    let kw_repay = extract_rag_keywords("信用卡还款");
    assert!(
        kw_repay.iter().any(|k| k == "还款"),
        "expected '还款' preserved in {kw_repay:?}"
    );

    let kw_expired = extract_rag_keywords("密码过期");
    assert!(
        kw_expired.iter().any(|k| k == "过期"),
        "expected '过期' preserved in {kw_expired:?}"
    );

    let kw_or_bills = extract_rag_keywords("最近有哪些发票或账单？");
    assert!(
        kw_or_bills.iter().any(|k| k == "发票"),
        "expected '发票' in {kw_or_bills:?}"
    );
    assert!(
        kw_or_bills.iter().any(|k| k == "账单"),
        "expected '账单' in {kw_or_bills:?}"
    );
    assert!(
        !kw_or_bills.iter().any(|k| k == "发票或账单"),
        "should split on '或', got {kw_or_bills:?}"
    );

    let kw_and = extract_rag_keywords("合同及报价单");
    assert!(
        kw_and.iter().any(|k| k == "合同"),
        "expected '合同' in {kw_and:?}"
    );
    assert!(
        kw_and.iter().any(|k| k == "报价单"),
        "expected '报价单' in {kw_and:?}"
    );
}

#[test]
fn extract_rag_keywords_handles_compound_and_long_cjk_runs() {
    let kw = extract_rag_keywords("阿里云发票和季度产品路线图报价单");
    assert!(kw.iter().any(|k| k == "阿里云"), "got {kw:?}");
    assert!(kw.iter().any(|k| k == "发票"), "got {kw:?}");
    assert!(kw.iter().any(|k| k == "报价单"), "got {kw:?}");
    assert!(kw.len() <= 12);
}

#[test]
fn extract_rag_keywords_handles_english_stopwords_dedup_and_cap() {
    let kw = extract_rag_keywords(
        "What are the latest invoices and Invoice PDFs from Stripe about Q2 billing?",
    );
    assert!(kw.iter().any(|k| k.eq_ignore_ascii_case("invoices")));
    assert!(kw.iter().any(|k| k.eq_ignore_ascii_case("stripe")));
    assert!(kw.iter().any(|k| k.eq_ignore_ascii_case("q2")));
    assert!(kw.iter().any(|k| k.eq_ignore_ascii_case("billing")));
    assert!(!kw.iter().any(|k| k.eq_ignore_ascii_case("what")));
    assert!(!kw.iter().any(|k| k.eq_ignore_ascii_case("the")));
    assert!(!kw.iter().any(|k| k.eq_ignore_ascii_case("from")));
    assert!(kw.len() <= 12);

    // Case-insensitive dedup
    let kw_dup = extract_rag_keywords("Stripe stripe STRIPE");
    assert_eq!(kw_dup.len(), 1);
}

#[test]
fn sanitize_briefing_result_strips_hallucinations_canonicalizes_and_dedups() {
    let candidates = vec![
        sample_candidate(
            "work:INBOX:10",
            "林知遥",
            "Q2 产品路线图与报价单",
            "附上最新版报价单 PDF",
            1_740_250_000,
        ),
        sample_candidate(
            "work:INBOX:11",
            "Stripe Billing",
            "Invoice #INV-4092",
            "Amount due $49.00",
            1_740_260_000,
        ),
    ];

    let raw = AiDailyBriefingResult {
        headline: "2 items need attention".to_owned(),
        generated_at_ts: 1_740_300_000,
        window_hours: 24,
        analyzed_count: 2,
        sections: vec![
            BriefingSection {
                kind: BriefingSectionKind::UrgentReplies,
                title: "Urgent Replies".to_owned(),
                items: vec![
                    BriefingItem {
                        message_id: MessageId::new("work:INBOX:10"),
                        sender_name: "Spoofed Name".to_owned(),
                        subject: "Spoofed Subject".to_owned(),
                        summary: "Please confirm the Q2 quote".to_owned(),
                        urgency: BriefingUrgency::High,
                        date_ts: 123,
                        is_read: false,
                        is_starred: false,
                        is_snoozed: false,
                        is_archived: false,
                    },
                    // Duplicate (same section.kind + message_id) -> must be dropped
                    BriefingItem {
                        message_id: MessageId::new("work:INBOX:10"),
                        sender_name: "Dup".to_owned(),
                        subject: "Dup".to_owned(),
                        summary: "Duplicate summary".to_owned(),
                        urgency: BriefingUrgency::Normal,
                        date_ts: 456,
                        is_read: false,
                        is_starred: false,
                        is_snoozed: false,
                        is_archived: false,
                    },
                    // Hallucinated ID -> must be dropped
                    BriefingItem {
                        message_id: MessageId::new("work:INBOX:9999"),
                        sender_name: "Ghost".to_owned(),
                        subject: "Fake".to_owned(),
                        summary: "Hallucinated".to_owned(),
                        urgency: BriefingUrgency::High,
                        date_ts: 789,
                        is_read: false,
                        is_starred: false,
                        is_snoozed: false,
                        is_archived: false,
                    },
                ],
            },
            // Section whose only item is hallucinated -> entire section must be dropped
            BriefingSection {
                kind: BriefingSectionKind::FollowUps,
                title: "Follow-Ups".to_owned(),
                items: vec![BriefingItem {
                    message_id: MessageId::new("nonexistent-id"),
                    sender_name: "Nobody".to_owned(),
                    subject: "Nothing".to_owned(),
                    summary: "Fake".to_owned(),
                    urgency: BriefingUrgency::Low,
                    date_ts: 0,
                    is_read: false,
                    is_starred: false,
                    is_snoozed: false,
                    is_archived: false,
                }],
            },
        ],
    };

    let sanitized = sanitize_briefing_result(raw, &candidates);
    assert_eq!(sanitized.sections.len(), 1);
    assert_eq!(
        sanitized.sections[0].kind,
        BriefingSectionKind::UrgentReplies
    );
    assert_eq!(sanitized.sections[0].items.len(), 1);
    let item = &sanitized.sections[0].items[0];
    assert_eq!(item.message_id, MessageId::new("work:INBOX:10"));
    assert_eq!(item.sender_name, "林知遥");
    assert_eq!(item.subject, "Q2 产品路线图与报价单");
    assert_eq!(item.date_ts, 1_740_250_000);
    assert_eq!(item.summary, "Please confirm the Q2 quote");
    assert_eq!(item.urgency, BriefingUrgency::High);
}

#[test]
fn sanitize_briefing_result_merges_duplicate_kinds_trims_ids_dedups_globally_and_fills_blank_summary()
 {
    let mut c_excerpt_only = sample_candidate("work:INBOX:20", "Ops", "Deploy Notice", "   ", 100);
    c_excerpt_only.excerpt = "  Full excerpt body text  ".to_owned();
    let mut c_subject_only = sample_candidate("work:INBOX:21", "HR", "Policy Update", "", 200);
    c_subject_only.excerpt = "   ".to_owned();
    let candidates = vec![
        sample_candidate("work:INBOX:10", "Stripe", "Receipt #1", "Paid $49.00", 300),
        sample_candidate(
            "work:INBOX:11",
            "FedEx",
            "Package Delivered",
            "Left at front door",
            400,
        ),
        c_excerpt_only,
        c_subject_only,
    ];

    let raw = AiDailyBriefingResult {
        headline: "Daily digest".to_owned(),
        generated_at_ts: 1_740_300_000,
        window_hours: 24,
        analyzed_count: 4,
        sections: vec![
            // First BillsAndDeliveries section (e.g. from "bills")
            BriefingSection {
                kind: BriefingSectionKind::BillsAndDeliveries,
                title: "Bills & Receipts".to_owned(),
                items: vec![BriefingItem {
                    message_id: MessageId::new("  work:INBOX:10  "),
                    sender_name: "Wrong".to_owned(),
                    subject: "Wrong".to_owned(),
                    summary: "   ".to_owned(), // fallback -> snippet ("Paid $49.00")
                    urgency: BriefingUrgency::Normal,
                    date_ts: 0,
                    is_read: false,
                    is_starred: false,
                    is_snoozed: false,
                    is_archived: false,
                }],
            },
            // Urgent section in between
            BriefingSection {
                kind: BriefingSectionKind::UrgentReplies,
                title: "Urgent Replies".to_owned(),
                items: vec![
                    BriefingItem {
                        message_id: MessageId::new("work:INBOX:20"),
                        sender_name: String::new(),
                        subject: String::new(),
                        summary: "".to_owned(), // fallback -> excerpt
                        urgency: BriefingUrgency::High,
                        date_ts: 0,
                        is_read: false,
                        is_starred: false,
                        is_snoozed: false,
                        is_archived: false,
                    },
                    // Same email already seen in BillsAndDeliveries -> globally deduplicated!
                    BriefingItem {
                        message_id: MessageId::new("work:INBOX:10"),
                        sender_name: String::new(),
                        subject: String::new(),
                        summary: "Duplicate across sections".to_owned(),
                        urgency: BriefingUrgency::High,
                        date_ts: 0,
                        is_read: false,
                        is_starred: false,
                        is_snoozed: false,
                        is_archived: false,
                    },
                ],
            },
            // Second BillsAndDeliveries section (e.g. from "deliveries") -> must merge into first!
            BriefingSection {
                kind: BriefingSectionKind::BillsAndDeliveries,
                title: "Deliveries".to_owned(),
                items: vec![
                    BriefingItem {
                        message_id: MessageId::new("work:INBOX:11\n"),
                        sender_name: String::new(),
                        subject: String::new(),
                        summary: "Package arrived".to_owned(),
                        urgency: BriefingUrgency::Low,
                        date_ts: 0,
                        is_read: false,
                        is_starred: false,
                        is_snoozed: false,
                        is_archived: false,
                    },
                    BriefingItem {
                        message_id: MessageId::new("work:INBOX:21"),
                        sender_name: String::new(),
                        subject: String::new(),
                        summary: "  ".to_owned(), // fallback -> subject
                        urgency: BriefingUrgency::Normal,
                        date_ts: 0,
                        is_read: false,
                        is_starred: false,
                        is_snoozed: false,
                        is_archived: false,
                    },
                ],
            },
        ],
    };

    let sanitized = sanitize_briefing_result(raw, &candidates);
    assert_eq!(
        sanitized.sections.len(),
        2,
        "duplicate kinds should merge: {:?}",
        sanitized.sections
    );
    // Preserves first-seen order and first-seen title
    assert_eq!(
        sanitized.sections[0].kind,
        BriefingSectionKind::BillsAndDeliveries
    );
    assert_eq!(sanitized.sections[0].title, "Bills & Receipts");
    assert_eq!(sanitized.sections[0].items.len(), 3);
    assert_eq!(
        sanitized.sections[0].items[0].message_id.as_str(),
        "work:INBOX:10"
    );
    assert_eq!(sanitized.sections[0].items[0].summary, "Paid $49.00");
    assert_eq!(
        sanitized.sections[0].items[1].message_id.as_str(),
        "work:INBOX:11"
    );
    assert_eq!(sanitized.sections[0].items[1].summary, "Package arrived");
    assert_eq!(
        sanitized.sections[0].items[2].message_id.as_str(),
        "work:INBOX:21"
    );
    assert_eq!(sanitized.sections[0].items[2].summary, "Policy Update");

    assert_eq!(
        sanitized.sections[1].kind,
        BriefingSectionKind::UrgentReplies
    );
    assert_eq!(sanitized.sections[1].items.len(), 1);
    assert_eq!(
        sanitized.sections[1].items[0].message_id.as_str(),
        "work:INBOX:20"
    );
    assert_eq!(
        sanitized.sections[1].items[0].summary,
        "Full excerpt body text"
    );
}

#[test]
fn sanitize_ask_citations_preserves_order_dedups_and_strips_hallucinations() {
    let candidates = vec![
        sample_candidate("m1", "Alice", "Subject 1", "Snippet 1", 100),
        sample_candidate("m2", "Bob", "Subject 2", "Snippet 2", 200),
    ];

    let cited = vec![
        "m2".to_owned(),
        "hallucinated".to_owned(),
        "m1".to_owned(),
        "m2".to_owned(),
        "M1".to_owned(), // case-sensitive mismatch -> stripped
    ];

    let out = sanitize_ask_citations(&cited, &candidates);
    assert_eq!(out.len(), 2);
    assert_eq!(out[0].message_id, MessageId::new("m2"));
    assert_eq!(out[0].sender_name, "Bob");
    assert_eq!(out[0].subject, "Subject 2");
    assert_eq!(out[0].snippet, "Snippet 2");
    assert_eq!(out[0].date_ts, 200);
    assert_eq!(out[1].message_id, MessageId::new("m1"));
    assert_eq!(out[1].sender_name, "Alice");
}

#[test]
fn sanitize_briefing_result_grounds_state_flags_from_candidates_and_preserves_archived() {
    let mut read_snoozed = sample_candidate(
        "work:INBOX:30",
        "Alice",
        "Project Kickoff",
        "Let us meet tomorrow.",
        1_740_270_000,
    );
    read_snoozed.is_read = true;
    read_snoozed.is_starred = false;
    read_snoozed.snooze_until_ts = Some(1_740_356_400);

    let mut starred_unread = sample_candidate(
        "work:INBOX:31",
        "Bob",
        "Design Sign-Off",
        "Please star for review.",
        1_740_280_000,
    );
    starred_unread.is_read = false;
    starred_unread.is_starred = true;
    starred_unread.snooze_until_ts = None;

    let raw = AiDailyBriefingResult {
        headline: "Morning briefing".to_owned(),
        generated_at_ts: 1_740_300_000,
        window_hours: 48,
        analyzed_count: 2,
        sections: vec![BriefingSection {
            kind: BriefingSectionKind::FollowUps,
            title: "Follow-Ups".to_owned(),
            items: vec![
                // AI draft had inverted read/starred/snoozed flags -> must be overwritten by candidate
                BriefingItem {
                    message_id: MessageId::new("work:INBOX:30"),
                    sender_name: String::new(),
                    subject: String::new(),
                    summary: "Snoozed until tomorrow".to_owned(),
                    urgency: BriefingUrgency::Normal,
                    date_ts: 0,
                    is_read: false,
                    is_starred: true,
                    is_snoozed: false,
                    is_archived: false,
                },
                BriefingItem {
                    message_id: MessageId::new("work:INBOX:31"),
                    sender_name: String::new(),
                    subject: String::new(),
                    summary: "Needs review".to_owned(),
                    urgency: BriefingUrgency::High,
                    date_ts: 0,
                    is_read: true,
                    is_starred: false,
                    is_snoozed: true,
                    is_archived: true,
                },
            ],
        }],
    };

    let sanitized = sanitize_briefing_result(raw, &[read_snoozed, starred_unread]);
    assert_eq!(sanitized.sections.len(), 1);
    let items = &sanitized.sections[0].items;
    assert_eq!(items.len(), 2);

    assert!(items[0].is_read);
    assert!(!items[0].is_starred);
    assert!(items[0].is_snoozed);
    assert!(!items[0].is_archived);

    assert!(!items[1].is_read);
    assert!(items[1].is_starred);
    assert!(!items[1].is_snoozed);
    assert!(items[1].is_archived);
}
