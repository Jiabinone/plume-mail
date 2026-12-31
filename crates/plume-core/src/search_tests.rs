use super::*;

#[test]
fn parses_all_structured_operators_and_text_terms() {
    let q = parse_search_query(
        r#"from:github TO:alice@example.com has:attachment is:unread is:starred category:primary after:2026-03-01 before:2026-03-31 account:demo-gmail "SQLite WAL" invoice"#,
    );
    assert_eq!(q.from, vec!["github"]);
    assert_eq!(q.to, vec!["alice@example.com"]);
    assert_eq!(q.has_attachment, Some(true));
    assert_eq!(q.is_read, Some(false));
    assert_eq!(q.is_starred, Some(true));
    assert_eq!(q.category, Some(MailCategory::Primary));
    assert_eq!(q.after_date.as_deref(), Some("2026-03-01"));
    assert_eq!(q.after_ts, Some(1_772_323_200)); // 2026-03-01T00:00:00Z
    assert_eq!(q.before_date.as_deref(), Some("2026-03-31"));
    assert_eq!(q.before_ts, Some(1_775_001_599)); // 2026-03-31T23:59:59Z
    assert_eq!(q.account.as_deref(), Some("demo-gmail"));
    assert_eq!(q.text_terms, vec!["SQLite WAL", "invoice"]);
    assert!(!q.is_empty());
    assert!(q.has_structured_filters());
}

#[test]
fn parses_quoted_operator_values_with_spaces() {
    let q = parse_search_query(r#"from:"Cloud Weekly" account:"Personal Gmail" to:"Bob Smith""#);
    assert_eq!(q.from, vec!["Cloud Weekly"]);
    assert_eq!(q.account.as_deref(), Some("Personal Gmail"));
    assert_eq!(q.to, vec!["Bob Smith"]);
    assert!(q.text_terms.is_empty());
}

#[test]
fn parses_operator_aliases_and_chinese_categories() {
    let q1 = parse_search_query("has:attachments is:read category:推广");
    assert_eq!(q1.has_attachment, Some(true));
    assert_eq!(q1.is_read, Some(true));
    assert_eq!(q1.category, Some(MailCategory::Promotions));

    let q2 = parse_search_query("has:file category:订阅");
    assert_eq!(q2.has_attachment, Some(true));
    assert_eq!(q2.category, Some(MailCategory::Newsletters));

    let q3 = parse_search_query("category:主要");
    assert_eq!(q3.category, Some(MailCategory::Primary));
}

#[test]
fn handles_leap_year_and_invalid_dates() {
    // 2024 is a leap year; 2024-02-29 is valid.
    let valid_leap = parse_search_query("after:2024/02/29 before:2024-02-29");
    assert_eq!(valid_leap.after_date.as_deref(), Some("2024-02-29"));
    assert_eq!(valid_leap.after_ts, Some(1_709_164_800)); // 2024-02-29T00:00:00Z
    assert_eq!(valid_leap.before_date.as_deref(), Some("2024-02-29"));
    assert_eq!(valid_leap.before_ts, Some(1_709_251_199)); // 2024-02-29T23:59:59Z
    assert!(valid_leap.text_terms.is_empty());

    // 2023 is not a leap year; 2023-02-29 must fall back to text_terms.
    let invalid_leap = parse_search_query("after:2023-02-29 before:2026-13-01");
    assert_eq!(invalid_leap.after_date, None);
    assert_eq!(invalid_leap.after_ts, None);
    assert_eq!(invalid_leap.before_date, None);
    assert_eq!(invalid_leap.before_ts, None);
    assert_eq!(
        invalid_leap.text_terms,
        vec!["after:2023-02-29", "before:2026-13-01"]
    );

    // Century non-leap (1900) vs 400-year leap (2000).
    assert!(parse_utc_date("1900-02-29").is_none());
    let y2k = parse_utc_date("2000-02-29").expect("2000-02-29 is a leap day");
    assert_eq!(y2k.0, "2000-02-29");
    assert_eq!(y2k.1, 951_782_400); // 2000-02-29T00:00:00Z
    assert_eq!(y2k.2, 951_868_799); // 2000-02-29T23:59:59Z
}

#[test]
fn preserves_unrecognized_colon_tokens_and_urls_as_text() {
    let q = parse_search_query(
        "Re: invoice https://example.com/a:b foo:bar is:unknown has:magic category:nope from:",
    );
    assert!(!q.has_structured_filters());
    assert_eq!(
        q.text_terms,
        vec![
            "Re:",
            "invoice",
            "https://example.com/a:b",
            "foo:bar",
            "is:unknown",
            "has:magic",
            "category:nope",
            "from:",
        ]
    );
}

#[test]
fn canonical_serializer_round_trips_idempotently() {
    let original = parse_search_query(
        r#"invoice account:"Personal Gmail" from:"Cloud Weekly" from:stripe is:unread is:starred has:attachment category:promotions after:2026/01/05 before:2026-01-12 "SQLite WAL" 发票"#,
    );
    let serialized = original.to_query_string();
    assert_eq!(
        serialized,
        r#"from:"Cloud Weekly" from:stripe has:attachment is:unread is:starred category:promotions after:2026-01-05 before:2026-01-12 account:"Personal Gmail" invoice "SQLite WAL" 发票"#
    );
    let reparsed = parse_search_query(&serialized);
    assert_eq!(reparsed, original);
    assert_eq!(reparsed.to_query_string(), serialized);
}

#[test]
fn empty_and_whitespace_queries_parse_to_empty() {
    let q = parse_search_query("   \t\n  ");
    assert!(q.is_empty());
    assert!(!q.has_structured_filters());
    assert_eq!(q.to_query_string(), "");
}

#[test]
fn normalize_syncs_dates_and_strips_invalid_or_blank_fields() {
    let mut q = StructuredSearchQuery {
        from: vec!["  github  ".to_owned(), " ".to_owned()],
        after_date: Some("2026/03/01".to_owned()),
        before_date: Some("2026-02-30".to_owned()),
        account: Some("   ".to_owned()),
        ..Default::default()
    };
    q.normalize();
    assert_eq!(q.from, vec!["github"]);
    assert_eq!(q.after_date.as_deref(), Some("2026-03-01"));
    assert_eq!(q.after_ts, Some(1_772_323_200));
    assert_eq!(q.before_date, None);
    assert_eq!(q.before_ts, None);
    assert_eq!(q.account, None);
}

#[test]
fn category_alias_table_matches_unified_spec() {
    for raw in ["primary", "MAIN", "important", "主要", "重要"] {
        assert_eq!(
            parse_category_alias(raw),
            Some(MailCategory::Primary),
            "expected primary for {raw}"
        );
        assert_eq!(
            parse_search_query(&format!("category:{raw}")).category,
            Some(MailCategory::Primary)
        );
    }
    for raw in [
        "promotions",
        "promotion",
        "promo",
        "ads",
        "ad",
        "推广",
        "促销",
        "广告",
    ] {
        assert_eq!(
            parse_category_alias(raw),
            Some(MailCategory::Promotions),
            "expected promotions for {raw}"
        );
        assert_eq!(
            parse_search_query(&format!("category:{raw}")).category,
            Some(MailCategory::Promotions)
        );
    }
    for raw in [
        "newsletters",
        "newsletter",
        "subscriptions",
        "subscription",
        "订阅",
        "通讯",
        "简报",
    ] {
        assert_eq!(
            parse_category_alias(raw),
            Some(MailCategory::Newsletters),
            "expected newsletters for {raw}"
        );
        assert_eq!(
            parse_search_query(&format!("category:{raw}")).category,
            Some(MailCategory::Newsletters)
        );
    }
    for raw in [
        "updates",
        "update",
        "notifications",
        "notification",
        "更新",
        "通知",
        "动态",
    ] {
        assert_eq!(
            parse_category_alias(raw),
            Some(MailCategory::Updates),
            "expected updates for {raw}"
        );
        assert_eq!(
            parse_search_query(&format!("category:{raw}")).category,
            Some(MailCategory::Updates)
        );
    }
    assert_eq!(parse_category_alias("unknown"), None);
}

#[test]
fn to_query_string_quotes_operator_like_text_terms_for_idempotence() {
    let q = StructuredSearchQuery {
        text_terms: vec![
            "from:github".to_owned(),
            "TO:alice@example.com".to_owned(),
            "has:attachment".to_owned(),
            "IS:unread".to_owned(),
            "category:primary".to_owned(),
            "after:2026-03-01".to_owned(),
            "before:2026-03-31".to_owned(),
            "account:work".to_owned(),
            "from:".to_owned(),
            "foo:bar".to_owned(),
            "plain".to_owned(),
        ],
        ..Default::default()
    };
    let serialized = q.to_query_string();
    assert_eq!(
        serialized,
        r#""from:github" "TO:alice@example.com" "has:attachment" "IS:unread" "category:primary" "after:2026-03-01" "before:2026-03-31" "account:work" from: foo:bar plain"#
    );
    let reparsed = parse_search_query(&serialized);
    assert_eq!(reparsed, q);
    assert_eq!(reparsed.to_query_string(), serialized);
}

#[test]
fn parses_serializes_and_normalizes_label_operators() {
    let q = parse_search_query(r#"LABEL:finance label:"Q4 Launch" is:unread invoice"#);
    assert_eq!(q.labels, vec!["finance", "Q4 Launch"]);
    assert_eq!(q.is_read, Some(false));
    assert_eq!(q.text_terms, vec!["invoice"]);
    assert!(q.has_structured_filters());

    let serialized = q.to_query_string();
    assert_eq!(
        serialized,
        r#"is:unread label:finance label:"Q4 Launch" invoice"#
    );
    let reparsed = parse_search_query(&serialized);
    assert_eq!(reparsed, q);

    // Bare `label:` without value stays in text_terms.
    let bare = parse_search_query("label:");
    assert!(bare.labels.is_empty());
    assert_eq!(bare.text_terms, vec!["label:"]);

    // Operator-like text term `label:finance` is quoted on serialization for idempotence.
    let literal_text = StructuredSearchQuery {
        text_terms: vec!["label:finance".to_owned()],
        ..Default::default()
    };
    let literal_ser = literal_text.to_query_string();
    assert_eq!(literal_ser, r#""label:finance""#);
    assert_eq!(parse_search_query(&literal_ser), literal_text);

    // Normalization trims and drops blank label entries.
    let mut dirty = StructuredSearchQuery {
        labels: vec![
            "  VIP  ".to_owned(),
            "   ".to_owned(),
            "重要客户".to_owned(),
        ],
        ..Default::default()
    };
    dirty.normalize();
    assert_eq!(dirty.labels, vec!["VIP", "重要客户"]);
}

#[test]
fn parses_and_serializes_is_muted_operator() {
    let q = parse_search_query("IS:MUTED from:team@example.com digest");
    assert_eq!(q.is_muted, Some(true));
    assert_eq!(q.from, vec!["team@example.com"]);
    assert_eq!(q.text_terms, vec!["digest"]);
    assert!(q.has_structured_filters());
    assert!(!q.is_empty());

    let serialized = q.to_query_string();
    assert_eq!(serialized, "from:team@example.com is:muted digest");
    assert_eq!(parse_search_query(&serialized), q);

    // Standalone is:muted
    let only_muted = parse_search_query("is:muted");
    assert_eq!(only_muted.is_muted, Some(true));
    assert!(only_muted.has_structured_filters());
    assert_eq!(only_muted.to_query_string(), "is:muted");
}
