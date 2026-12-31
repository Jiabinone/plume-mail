use super::*;

fn valid_rule() -> MailRule {
    MailRule {
        id: "rule-1".to_owned(),
        name: "Star Stripe invoices".to_owned(),
        enabled: true,
        account_id: None,
        match_mode: RuleMatchMode::All,
        conditions: vec![RuleCondition {
            field: RuleConditionField::FromDomain,
            op: RuleConditionOp::Equals,
            value: "stripe.com".to_owned(),
        }],
        actions: vec![RuleAction {
            kind: RuleActionKind::Star,
            value: None,
        }],
        stop_processing: false,
        priority: 10,
        hit_count: 0,
        last_hit_ts: None,
        created_at_ts: 1_700_000_000,
        updated_at_ts: 1_700_000_000,
    }
}

#[test]
fn validate_rule_rejects_invalid_names_counts_and_field_op_values() {
    assert!(validate_rule(&valid_rule()).is_ok());

    // Blank name and >120 char name
    let mut r = valid_rule();
    r.name = "   ".to_owned();
    assert!(validate_rule(&r).is_err());

    let mut r = valid_rule();
    r.name = "a".repeat(121);
    assert!(validate_rule(&r).is_err());

    // 120 Chinese characters is allowed
    let mut r = valid_rule();
    r.name = "规".repeat(120);
    assert!(validate_rule(&r).is_ok());

    // Empty or >10 conditions
    let mut r = valid_rule();
    r.conditions.clear();
    assert!(validate_rule(&r).is_err());

    let mut r = valid_rule();
    r.conditions = vec![
        RuleCondition {
            field: RuleConditionField::Subject,
            op: RuleConditionOp::Contains,
            value: "invoice".to_owned(),
        };
        11
    ];
    assert!(validate_rule(&r).is_err());

    // Empty or >6 actions
    let mut r = valid_rule();
    r.actions.clear();
    assert!(validate_rule(&r).is_err());

    let mut r = valid_rule();
    r.actions = vec![
        RuleAction {
            kind: RuleActionKind::Star,
            value: None,
        };
        7
    ];
    assert!(validate_rule(&r).is_err());

    // HasAttachment / HasUnsubscribe must use Is/Equals and true/false
    for field in [
        RuleConditionField::HasAttachment,
        RuleConditionField::HasUnsubscribe,
    ] {
        let mut bad_op = valid_rule();
        bad_op.conditions = vec![RuleCondition {
            field,
            op: RuleConditionOp::Contains,
            value: "true".to_owned(),
        }];
        assert!(validate_rule(&bad_op).is_err());

        let mut bad_val = valid_rule();
        bad_val.conditions = vec![RuleCondition {
            field,
            op: RuleConditionOp::Is,
            value: "yes".to_owned(),
        }];
        assert!(validate_rule(&bad_val).is_err());

        let mut ok_eq = valid_rule();
        ok_eq.conditions = vec![RuleCondition {
            field,
            op: RuleConditionOp::Equals,
            value: "FALSE".to_owned(),
        }];
        assert!(validate_rule(&ok_eq).is_ok());
    }

    // Category must use Is/Equals and valid MailCategory
    let mut bad_cat_op = valid_rule();
    bad_cat_op.conditions = vec![RuleCondition {
        field: RuleConditionField::Category,
        op: RuleConditionOp::EndsWith,
        value: "primary".to_owned(),
    }];
    assert!(validate_rule(&bad_cat_op).is_err());

    let mut bad_cat_val = valid_rule();
    bad_cat_val.conditions = vec![RuleCondition {
        field: RuleConditionField::Category,
        op: RuleConditionOp::Is,
        value: "unknown_bucket".to_owned(),
    }];
    assert!(validate_rule(&bad_cat_val).is_err());

    // FromDomain rejects empty/whitespace/dot-only and accepts leading @ or .
    for bad in ["   ", "@", ".", "bad domain.com"] {
        let mut r = valid_rule();
        r.conditions = vec![RuleCondition {
            field: RuleConditionField::FromDomain,
            op: RuleConditionOp::Equals,
            value: bad.to_owned(),
        }];
        assert!(
            validate_rule(&r).is_err(),
            "expected err for domain {bad:?}"
        );
    }
    for ok in ["@stripe.com", ".stripe.com", "mail.stripe.com"] {
        let mut r = valid_rule();
        r.conditions = vec![RuleCondition {
            field: RuleConditionField::FromDomain,
            op: RuleConditionOp::Equals,
            value: ok.to_owned(),
        }];
        assert!(validate_rule(&r).is_ok(), "expected ok for domain {ok:?}");
    }

    // Text fields reject empty trimmed values
    for field in [
        RuleConditionField::From,
        RuleConditionField::To,
        RuleConditionField::Subject,
        RuleConditionField::Body,
    ] {
        let mut r = valid_rule();
        r.conditions = vec![RuleCondition {
            field,
            op: RuleConditionOp::Contains,
            value: "   ".to_owned(),
        }];
        assert!(validate_rule(&r).is_err());
    }

    // MoveToFolder rejects missing/blank/traversal/control chars
    for bad in [
        None,
        Some(""),
        Some("   "),
        Some("../Trash"),
        Some("A/..\0"),
    ] {
        let mut r = valid_rule();
        r.actions = vec![RuleAction {
            kind: RuleActionKind::MoveToFolder,
            value: bad.map(ToOwned::to_owned),
        }];
        assert!(validate_rule(&r).is_err());
    }
    let mut ok_move = valid_rule();
    ok_move.actions = vec![RuleAction {
        kind: RuleActionKind::MoveToFolder,
        value: Some("Projects/Invoices".to_owned()),
    }];
    assert!(validate_rule(&ok_move).is_ok());

    // SetCategory requires valid MailCategory
    let mut bad_set_cat = valid_rule();
    bad_set_cat.actions = vec![RuleAction {
        kind: RuleActionKind::SetCategory,
        value: Some("spam".to_owned()),
    }];
    assert!(validate_rule(&bad_set_cat).is_err());

    // MarkNeedsReply requires true/false
    for bad in [None, Some(""), Some("1")] {
        let mut r = valid_rule();
        r.actions = vec![RuleAction {
            kind: RuleActionKind::MarkNeedsReply,
            value: bad.map(ToOwned::to_owned),
        }];
        assert!(validate_rule(&r).is_err());
    }
    let mut ok_nr = valid_rule();
    ok_nr.actions = vec![RuleAction {
        kind: RuleActionKind::MarkNeedsReply,
        value: Some("true".to_owned()),
    }];
    assert!(validate_rule(&ok_nr).is_ok());
}

fn sample_input<'a>(to_addrs: &'a [String]) -> RuleEvalInput<'a> {
    RuleEvalInput {
        account_id: "work",
        from_addr: "billing@mail.stripe.com",
        from_name: Some("Stripe Billing"),
        to_addrs,
        subject: "Your Stripe Invoice #2026-0412",
        snippet: "Amount due: $49.00",
        text_body: "Thank you for using Stripe. Your monthly invoice is ready.",
        has_attachments: true,
        category: MailCategory::Updates,
        has_unsubscribe: true,
    }
}

#[test]
fn evaluate_rule_enforces_domain_boundary_and_account_scope() {
    let to = vec!["alice@example.com".to_owned()];
    let mut rule = valid_rule();
    rule.conditions = vec![RuleCondition {
        field: RuleConditionField::FromDomain,
        op: RuleConditionOp::Equals,
        value: "stripe.com".to_owned(),
    }];

    // Subdomain matches
    assert!(evaluate_rule(&rule, &sample_input(&to)));

    // Exact domain matches (case-insensitive)
    let exact = RuleEvalInput {
        from_addr: "Support@STRIPE.COM",
        ..sample_input(&to)
    };
    assert!(evaluate_rule(&rule, &exact));

    // Lookalike suffix domain MUST NOT match!
    let evil = RuleEvalInput {
        from_addr: "billing@evilstripe.com",
        ..sample_input(&to)
    };
    assert!(!evaluate_rule(&rule, &evil));

    // Prefix spoofing domain MUST NOT match!
    let spoof = RuleEvalInput {
        from_addr: "billing@stripe.com.evil.org",
        ..sample_input(&to)
    };
    assert!(!evaluate_rule(&rule, &spoof));

    // Leading @ or . in rule value is normalized cleanly
    let mut leading_at = rule.clone();
    leading_at.conditions[0].value = "@stripe.com".to_owned();
    assert!(evaluate_rule(&leading_at, &sample_input(&to)));
    assert!(!evaluate_rule(&leading_at, &evil));

    // Account scope mismatch returns false
    let mut scoped = rule.clone();
    scoped.account_id = Some(AccountId::new("personal"));
    assert!(!evaluate_rule(&scoped, &sample_input(&to)));
    scoped.account_id = Some(AccountId::new("work"));
    assert!(evaluate_rule(&scoped, &sample_input(&to)));
}

#[test]
fn evaluate_rule_handles_all_any_modes_fields_and_operators() {
    let to = vec!["finance@acme.io".to_owned(), "alice@example.com".to_owned()];
    let input = sample_input(&to);

    // MatchMode::All with multiple conditions across fields
    let mut all_rule = valid_rule();
    all_rule.match_mode = RuleMatchMode::All;
    all_rule.conditions = vec![
        RuleCondition {
            field: RuleConditionField::From,
            op: RuleConditionOp::Contains,
            value: "stripe billing".to_owned(),
        },
        RuleCondition {
            field: RuleConditionField::To,
            op: RuleConditionOp::EndsWith,
            value: "@acme.io".to_owned(),
        },
        RuleCondition {
            field: RuleConditionField::Subject,
            op: RuleConditionOp::Contains,
            value: "invoice".to_owned(),
        },
        RuleCondition {
            field: RuleConditionField::Subject,
            op: RuleConditionOp::NotContains,
            value: "canceled".to_owned(),
        },
        RuleCondition {
            field: RuleConditionField::Body,
            op: RuleConditionOp::Contains,
            value: "monthly invoice".to_owned(),
        },
        RuleCondition {
            field: RuleConditionField::HasAttachment,
            op: RuleConditionOp::Is,
            value: "true".to_owned(),
        },
        RuleCondition {
            field: RuleConditionField::Category,
            op: RuleConditionOp::Is,
            value: "updates".to_owned(),
        },
        RuleCondition {
            field: RuleConditionField::HasUnsubscribe,
            op: RuleConditionOp::Equals,
            value: "true".to_owned(),
        },
    ];
    assert!(evaluate_rule(&all_rule, &input));

    // Breaking one condition fails All, succeeds Any
    all_rule.conditions.push(RuleCondition {
        field: RuleConditionField::Subject,
        op: RuleConditionOp::Contains,
        value: "urgent".to_owned(),
    });
    assert!(!evaluate_rule(&all_rule, &input));

    all_rule.match_mode = RuleMatchMode::Any;
    assert!(evaluate_rule(&all_rule, &input));

    // Body falls back to snippet when text_body is empty
    let snippet_only = RuleEvalInput {
        text_body: "",
        ..sample_input(&to)
    };
    let mut body_rule = valid_rule();
    body_rule.conditions = vec![RuleCondition {
        field: RuleConditionField::Body,
        op: RuleConditionOp::Contains,
        value: "$49.00".to_owned(),
    }];
    assert!(evaluate_rule(&body_rule, &snippet_only));

    // NotContains returns false when matched
    let mut not_contains = valid_rule();
    not_contains.conditions = vec![RuleCondition {
        field: RuleConditionField::Subject,
        op: RuleConditionOp::NotContains,
        value: "Invoice".to_owned(),
    }];
    assert!(!evaluate_rule(&not_contains, &input));

    // FromDomain EndsWith respects domain boundary too
    let mut tld_rule = valid_rule();
    tld_rule.conditions = vec![RuleCondition {
        field: RuleConditionField::FromDomain,
        op: RuleConditionOp::EndsWith,
        value: ".com".to_owned(),
    }];
    assert!(evaluate_rule(&tld_rule, &input));
    let fake_tld = RuleEvalInput {
        from_addr: "a@site.fakecom",
        ..sample_input(&to)
    };
    assert!(!evaluate_rule(&tld_rule, &fake_tld));
}

#[test]
fn normalize_rule_canonicalizes_loose_ai_inputs_and_passes_validation() {
    let mut rule = MailRule {
        id: "r-ai-loose".to_owned(),
        name: "  Normalize loose AI draft  ".to_owned(),
        enabled: true,
        account_id: None,
        match_mode: RuleMatchMode::All,
        conditions: vec![
            RuleCondition {
                field: RuleConditionField::HasAttachment,
                op: RuleConditionOp::Equals,
                value: " TRUE ".to_owned(),
            },
            RuleCondition {
                field: RuleConditionField::HasUnsubscribe,
                op: RuleConditionOp::Equals,
                value: "False".to_owned(),
            },
            RuleCondition {
                field: RuleConditionField::Category,
                op: RuleConditionOp::Equals,
                value: " promo ".to_owned(),
            },
            RuleCondition {
                field: RuleConditionField::Category,
                op: RuleConditionOp::Is,
                value: "Newsletter".to_owned(),
            },
            RuleCondition {
                field: RuleConditionField::FromDomain,
                op: RuleConditionOp::Is,
                value: " @Mail.Stripe.COM. ".to_owned(),
            },
            RuleCondition {
                field: RuleConditionField::Subject,
                op: RuleConditionOp::Is,
                value: "  Invoice  ".to_owned(),
            },
        ],
        actions: vec![
            RuleAction {
                kind: RuleActionKind::MarkRead,
                value: Some("yes".to_owned()),
            },
            RuleAction {
                kind: RuleActionKind::Star,
                value: Some("true".to_owned()),
            },
            RuleAction {
                kind: RuleActionKind::Archive,
                value: Some("Archive".to_owned()),
            },
            RuleAction {
                kind: RuleActionKind::SetCategory,
                value: Some(" promo ".to_owned()),
            },
            RuleAction {
                kind: RuleActionKind::MarkNeedsReply,
                value: Some(" FALSE ".to_owned()),
            },
            RuleAction {
                kind: RuleActionKind::MoveToFolder,
                value: Some("  Finance/Invoices  ".to_owned()),
            },
        ],
        stop_processing: false,
        priority: 10,
        hit_count: 0,
        last_hit_ts: None,
        created_at_ts: 1_700_000_000,
        updated_at_ts: 1_700_000_000,
    };

    normalize_rule(&mut rule);

    assert_eq!(rule.name, "Normalize loose AI draft");
    assert_eq!(rule.conditions[0].op, RuleConditionOp::Is);
    assert_eq!(rule.conditions[0].value, "true");
    assert_eq!(rule.conditions[1].op, RuleConditionOp::Is);
    assert_eq!(rule.conditions[1].value, "false");
    assert_eq!(rule.conditions[2].op, RuleConditionOp::Is);
    assert_eq!(rule.conditions[2].value, "promotions");
    assert_eq!(rule.conditions[3].op, RuleConditionOp::Is);
    assert_eq!(rule.conditions[3].value, "newsletters");
    assert_eq!(rule.conditions[4].op, RuleConditionOp::Equals);
    assert_eq!(rule.conditions[4].value, "mail.stripe.com");
    assert_eq!(rule.conditions[5].op, RuleConditionOp::Equals);
    assert_eq!(rule.conditions[5].value, "Invoice");

    assert_eq!(rule.actions[0].value, None);
    assert_eq!(rule.actions[1].value, None);
    assert_eq!(rule.actions[2].value, None);
    assert_eq!(rule.actions[3].value.as_deref(), Some("promotions"));
    assert_eq!(rule.actions[4].value.as_deref(), Some("false"));
    assert_eq!(rule.actions[5].value.as_deref(), Some("Finance/Invoices"));

    assert!(validate_rule(&rule).is_ok());
}
