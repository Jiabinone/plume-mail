use super::*;

#[test]
fn parses_rfc8601_authentication_results_with_nested_comments_and_topmost_precedence() {
    let header = concat!(
        "mx.google.com;\n",
        "  dkim=pass (2048-bit key (rsa-sha256) header.d=github.com) header.i=@github.com;\n",
        "  spf=softfail (google.com: domain of sender (nested (info)) designates 1.2.3.4) smtp.mailfrom=a@b.com;\n",
        "  dmarc=fail (p=REJECT sp=REJECT dis=NONE) header.from=paypal.com\n",
        "legacy.relay.example;\n",
        "  dkim=fail; spf=pass; dmarc=pass",
    );
    let res = parse_authentication_results(Some(header));
    assert_eq!(res.dkim, AuthCheckStatus::Pass);
    assert_eq!(res.spf, AuthCheckStatus::Softfail);
    assert_eq!(res.dmarc, AuthCheckStatus::Fail);

    let err_header = "mx.example.com; spf=temperror; dkim=permerror; dmarc=policy";
    let err_res = parse_authentication_results(Some(err_header));
    assert_eq!(err_res.spf, AuthCheckStatus::Neutral);
    assert_eq!(err_res.dkim, AuthCheckStatus::Neutral);
    assert_eq!(err_res.dmarc, AuthCheckStatus::Fail);

    assert_eq!(
        parse_authentication_results(None),
        EmailAuthResults::default()
    );
}

#[test]
fn authentication_results_blocks_quoted_forging_lower_mta_forging_and_handles_cfws() {
    // 1. Quoted ptype.property value containing fake dkim=pass / dmarc=pass must NOT forge pass
    let quoted_forge =
        r#"mx.google.com; spf=fail smtp.mailfrom="x dkim=pass dmarc=pass "@attacker.com"#;
    let res_quoted = parse_authentication_results(Some(quoted_forge));
    assert_eq!(res_quoted.spf, AuthCheckStatus::Fail);
    assert_eq!(res_quoted.dkim, AuthCheckStatus::None);
    assert_eq!(res_quoted.dmarc, AuthCheckStatus::None);

    // Quoted semicolon inside property value must NOT split into a fake resinfo segment
    let quoted_semi =
        r#"mx.google.com; spf=fail smtp.mailfrom="x; dkim=pass; dmarc=pass"@attacker.com"#;
    let res_semi = parse_authentication_results(Some(quoted_semi));
    assert_eq!(res_semi.spf, AuthCheckStatus::Fail);
    assert_eq!(res_semi.dkim, AuthCheckStatus::None);
    assert_eq!(res_semi.dmarc, AuthCheckStatus::None);

    // 2. Lower forged header with different authserv-id MUST NOT fill missing mechanisms in topmost header
    let lower_forged = "mx.google.com; spf=fail\nforged.attacker; dkim=pass; dmarc=pass";
    let res_lower = parse_authentication_results(Some(lower_forged));
    assert_eq!(res_lower.spf, AuthCheckStatus::Fail);
    assert_eq!(res_lower.dkim, AuthCheckStatus::None);
    assert_eq!(res_lower.dmarc, AuthCheckStatus::None);

    // Same authserv-id (case-insensitive) on a second header IS trusted
    let same_mta = "mx.google.com; spf=pass\r\nMX.GOOGLE.COM;\r\n\tdkim=pass; dmarc=pass";
    let res_same = parse_authentication_results(Some(same_mta));
    assert_eq!(res_same.spf, AuthCheckStatus::Pass);
    assert_eq!(res_same.dkim, AuthCheckStatus::Pass);
    assert_eq!(res_same.dmarc, AuthCheckStatus::Pass);

    // Topmost header omitting authserv-id MUST ignore all subsequent header lines
    let no_authserv = "spf=fail\nforged.attacker; dkim=pass; dmarc=pass";
    let res_no_authserv = parse_authentication_results(Some(no_authserv));
    assert_eq!(res_no_authserv.spf, AuthCheckStatus::Fail);
    assert_eq!(res_no_authserv.dkim, AuthCheckStatus::None);
    assert_eq!(res_no_authserv.dmarc, AuthCheckStatus::None);

    // 3. CFWS around '=' must parse as Fail/Pass
    let cfws = "mx.google.com;\r\n  spf = fail (bad ip) smtp.mailfrom=evil@attacker.com;\r\n  dkim (rsa) = (ok) pass;\r\n  dmarc = fail reason=\"dkim=pass\"";
    let res_cfws = parse_authentication_results(Some(cfws));
    assert_eq!(res_cfws.spf, AuthCheckStatus::Fail);
    assert_eq!(res_cfws.dkim, AuthCheckStatus::Pass);
    assert_eq!(res_cfws.dmarc, AuthCheckStatus::Fail);
}

#[test]
fn detects_auth_failures_with_expected_risk_levels() {
    let dmarc_fail = analyze_message_security(&SecurityAnalysisInput {
        auth: EmailAuthResults {
            spf: AuthCheckStatus::Pass,
            dkim: AuthCheckStatus::Pass,
            dmarc: AuthCheckStatus::Fail,
        },
        from_addr: "alerts@bank.example",
        ..Default::default()
    });
    assert_eq!(dmarc_fail.risk_level, SecurityRiskLevel::High);
    assert!(
        dmarc_fail
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::DmarcFail
                && s.severity == SecurityRiskLevel::High)
    );

    let both_fail = analyze_message_security(&SecurityAnalysisInput {
        auth: EmailAuthResults {
            spf: AuthCheckStatus::Fail,
            dkim: AuthCheckStatus::Fail,
            dmarc: AuthCheckStatus::None,
        },
        from_addr: "alerts@bank.example",
        ..Default::default()
    });
    assert_eq!(both_fail.risk_level, SecurityRiskLevel::High);

    let single_spf = analyze_message_security(&SecurityAnalysisInput {
        auth: EmailAuthResults {
            spf: AuthCheckStatus::Fail,
            dkim: AuthCheckStatus::Pass,
            dmarc: AuthCheckStatus::Pass,
        },
        from_addr: "alerts@bank.example",
        ..Default::default()
    });
    assert_eq!(single_spf.risk_level, SecurityRiskLevel::Caution);
    assert!(
        single_spf
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::SpfFail
                && s.severity == SecurityRiskLevel::Caution)
    );
}

#[test]
fn detects_display_name_spoofing_without_false_positives() {
    let email_spoof = analyze_message_security(&SecurityAnalysisInput {
        from_name: Some("ceo@acme.com"),
        from_addr: "evil@attacker.xyz",
        ..Default::default()
    });
    assert_eq!(email_spoof.risk_level, SecurityRiskLevel::High);
    assert!(
        email_spoof
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::DisplayNameSpoof)
    );

    let brand_spoof = analyze_message_security(&SecurityAnalysisInput {
        from_name: Some("PayPal Security"),
        from_addr: "alert@random.example",
        ..Default::default()
    });
    assert_eq!(brand_spoof.risk_level, SecurityRiskLevel::High);
    assert!(
        brand_spoof
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::DisplayNameSpoof)
    );

    let zh_brand_spoof = analyze_message_security(&SecurityAnalysisInput {
        from_name: Some("支付宝官方客服"),
        from_addr: "notice@phish-pay.xyz",
        ..Default::default()
    });
    assert_eq!(zh_brand_spoof.risk_level, SecurityRiskLevel::High);

    let legit_brand = analyze_message_security(&SecurityAnalysisInput {
        from_name: Some("GitHub"),
        from_addr: "notifications@github.com",
        ..Default::default()
    });
    assert_eq!(legit_brand.risk_level, SecurityRiskLevel::None);
    assert!(legit_brand.signals.is_empty());
}

#[test]
fn detects_quoted_angle_smuggling_zero_width_and_second_embedded_email_spoofs() {
    // 1. Quoted <...> smuggling in From / Reply-To
    let raw_smuggled = r#""<ceo@acme.com>" <attacker@gmail.com>"#;
    assert_eq!(
        parse_mailbox(raw_smuggled),
        (
            Some("<ceo@acme.com>".to_owned()),
            Some("attacker@gmail.com".to_owned())
        )
    );
    assert_eq!(
        parse_mailbox(r#""Quoted \"CEO\"" <ceo@acme.com>"#),
        (
            Some("Quoted \"CEO\"".to_owned()),
            Some("ceo@acme.com".to_owned())
        )
    );
    assert_eq!(
        normalize_email_address(raw_smuggled).as_deref(),
        Some("attacker@gmail.com")
    );

    let fallback_spoof = analyze_message_security(&SecurityAnalysisInput {
        from_name: None,
        from_addr: raw_smuggled,
        ..Default::default()
    });
    assert_eq!(fallback_spoof.risk_level, SecurityRiskLevel::High);
    assert!(
        fallback_spoof
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::DisplayNameSpoof)
    );

    // 2. Zero-width characters hiding brand or email in display_name
    let zw_brand = analyze_message_security(&SecurityAnalysisInput {
        from_name: Some("Pay\u{200B}Pal Security"),
        from_addr: "alert@random.example",
        ..Default::default()
    });
    assert_eq!(zw_brand.risk_level, SecurityRiskLevel::High);
    assert!(
        zw_brand
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::DisplayNameSpoof)
    );

    // 3. Second embedded email in display_name must not be masked by first matching sender
    let second_email = analyze_message_security(&SecurityAnalysisInput {
        from_name: Some("evil@attacker.xyz / ceo@acme.com"),
        from_addr: "evil@attacker.xyz",
        ..Default::default()
    });
    assert_eq!(second_email.risk_level, SecurityRiskLevel::High);
    assert!(
        second_email
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::DisplayNameSpoof)
    );
}

#[test]
fn detects_reply_to_mismatch_with_multipart_tld_awareness() {
    // Legitimate subdomain under .com.cn must produce zero false positives.
    let legit_cn = analyze_message_security(&SecurityAnalysisInput {
        from_name: Some("Navicat Offers"),
        from_addr: "offers@marketing.navicat.com.cn",
        reply_to: Some("Support <support@navicat.com.cn>"),
        ..Default::default()
    });
    assert_eq!(legit_cn.risk_level, SecurityRiskLevel::None);
    assert!(legit_cn.signals.is_empty());
    assert_eq!(legit_cn.reply_to.as_deref(), Some("support@navicat.com.cn"));

    // Different corporate domain -> Caution
    let diff_corp = analyze_message_security(&SecurityAnalysisInput {
        from_addr: "billing@acme.com",
        reply_to: Some("billing@partner-agency.org"),
        ..Default::default()
    });
    assert_eq!(diff_corp.risk_level, SecurityRiskLevel::Caution);
    assert!(
        diff_corp
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::ReplyToMismatch
                && s.severity == SecurityRiskLevel::Caution)
    );

    // Freemail Reply-To from corporate From -> High
    let freemail_escalated = analyze_message_security(&SecurityAnalysisInput {
        from_addr: "ceo@acme.com",
        reply_to: Some("ceo.urgent@gmail.com"),
        ..Default::default()
    });
    assert_eq!(freemail_escalated.risk_level, SecurityRiskLevel::High);
    assert!(
        freemail_escalated
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::ReplyToMismatch
                && s.severity == SecurityRiskLevel::High)
    );
}

#[test]
fn detects_punycode_and_mixed_script_homographs_across_sender_reply_to_and_links() {
    let punycode_sender = analyze_message_security(&SecurityAnalysisInput {
        from_addr: "security@xn--pple-43d.com",
        ..Default::default()
    });
    assert_eq!(punycode_sender.risk_level, SecurityRiskLevel::High);
    assert!(
        punycode_sender
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::PunycodeOrHomograph
                && s.severity == SecurityRiskLevel::High)
    );

    // Cyrillic 'а' (U+0430) mixed with Latin "pple"
    let homograph_reply = analyze_message_security(&SecurityAnalysisInput {
        from_addr: "help@safe.example",
        reply_to: Some("support@\u{0430}pple.com"),
        ..Default::default()
    });
    assert_eq!(homograph_reply.risk_level, SecurityRiskLevel::High);
    assert!(
        homograph_reply
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::PunycodeOrHomograph)
    );

    // Punycode link in HTML body
    let punycode_link = analyze_message_security(&SecurityAnalysisInput {
        from_addr: "news@safe.example",
        html_body: Some(r#"<a href="https://xn--pypal-4ve.com/login">Sign in</a>"#),
        ..Default::default()
    });
    assert_eq!(punycode_link.risk_level, SecurityRiskLevel::High);
    assert!(
        punycode_link
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::PunycodeOrHomograph)
    );

    // Whole-script Cyrillic label ("аррӏе") + Latin TLD (".com")
    let whole_cyrillic = "\u{0430}\u{0440}\u{0440}\u{04CF}\u{0435}.com";
    assert!(
        is_punycode_or_homograph_host(whole_cyrillic),
        "whole-script Cyrillic + Latin TLD must be flagged"
    );
    // Whole-script Greek label + Latin TLD
    let whole_greek = "\u{03C0}\u{03B1}\u{03C5}\u{03C0}\u{03B1}\u{03BB}.com";
    assert!(
        is_punycode_or_homograph_host(whole_greek),
        "whole-script Greek + Latin TLD must be flagged"
    );
    assert!(!is_punycode_or_homograph_host("apple.com"));
    assert!(!is_punycode_or_homograph_host("marketing.navicat.com.cn"));

    let whole_script_sender = analyze_message_security(&SecurityAnalysisInput {
        from_addr: &format!("security@{whole_cyrillic}"),
        ..Default::default()
    });
    assert_eq!(whole_script_sender.risk_level, SecurityRiskLevel::High);
    assert!(
        whole_script_sender
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::PunycodeOrHomograph)
    );
}

#[test]
fn detects_mismatched_html_links_and_deduplicates_without_false_positives() {
    let html = r#"
        <p><a href="https://evil-phish.example/login"><span>https://www.paypal.com/verify</span></a></p>
        <p><a href="https://evil-phish.example/login">https://www.paypal.com/verify</a></p>
        <p><a href="https://steal.example/a">apple.com/account</a></p>
        <p><a href="https://github.com/plume/mail">https://www.github.com/plume/mail</a></p>
        <p><a href="https://marketing.navicat.com.cn/deal">navicat.com.cn/deal</a></p>
        <p><a href="https://docs.example.com/guide">Read the guide</a></p>
    "#;
    let report = analyze_message_security(&SecurityAnalysisInput {
        from_addr: "notice@example.com",
        html_body: Some(html),
        ..Default::default()
    });
    assert_eq!(report.risk_level, SecurityRiskLevel::High);
    assert!(
        report
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::MismatchedLinks
                && s.severity == SecurityRiskLevel::High)
    );
    assert_eq!(report.mismatched_links.len(), 2);
    assert_eq!(report.mismatched_links[0].display_host, "www.paypal.com");
    assert_eq!(report.mismatched_links[0].target_host, "evil-phish.example");
    assert_eq!(
        report.mismatched_links[0].href,
        "https://evil-phish.example/login"
    );
    assert_eq!(report.mismatched_links[1].display_host, "apple.com");
    assert_eq!(report.mismatched_links[1].target_host, "steal.example");
}

#[test]
fn detects_html_parser_differential_evasions_and_url_userinfo_spoofing() {
    let cases: &[(&str, &str)] = &[
        (
            "entity_encoded_href",
            r#"<a href="https://&#x65;vil.com/auth">https://www.paypal.com/verify</a>"#,
        ),
        (
            "unquoted_href",
            r#"<a href=https://evil.com/auth>https://www.paypal.com/verify</a>"#,
        ),
        (
            "leading_space_href",
            r#"<a href=" https://evil.com/auth">https://www.paypal.com/verify</a>"#,
        ),
        (
            "gt_in_title_attr",
            r#"<a title="1 > 2" href="https://evil.com/auth">https://www.paypal.com/verify</a>"#,
        ),
        (
            "inline_span_split",
            r#"<a href="https://evil.com/auth">https://www.<span>paypal</span>.com/verify</a>"#,
        ),
        (
            "zero_width_split",
            "<a href=\"https://evil.com/auth\">pay\u{200B}pal.com</a>",
        ),
        (
            "userinfo_spoof_plain_text",
            r#"<a href="https://www.paypal.com@evil.com/login">Sign in</a>"#,
        ),
        (
            "userinfo_spoof_matching_text",
            r#"<a href="https://www.paypal.com@evil.com/login">https://www.paypal.com/login</a>"#,
        ),
    ];

    for (label, html) in cases {
        let report = analyze_message_security(&SecurityAnalysisInput {
            from_addr: "notice@example.com",
            html_body: Some(html),
            ..Default::default()
        });
        assert_eq!(
            report.risk_level,
            SecurityRiskLevel::High,
            "case '{label}' must be flagged High risk"
        );
        assert!(
            report
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::MismatchedLinks),
            "case '{label}' must emit MismatchedLinks signal"
        );
        assert_eq!(
            report.mismatched_links.len(),
            1,
            "case '{label}' must produce 1 MismatchedLink, got {:?}",
            report.mismatched_links
        );
        assert_eq!(
            report.mismatched_links[0].target_host, "evil.com",
            "case '{label}' target_host mismatch"
        );
    }
}

#[test]
fn serializes_security_report_using_locked_snake_case_contract() {
    let report = MessageSecurityReport {
        auth: EmailAuthResults {
            spf: AuthCheckStatus::Softfail,
            dkim: AuthCheckStatus::Pass,
            dmarc: AuthCheckStatus::Fail,
        },
        reply_to: Some("scam@gmail.com".to_owned()),
        risk_level: SecurityRiskLevel::High,
        signals: vec![SecuritySignal {
            kind: SecuritySignalKind::DmarcFail,
            severity: SecurityRiskLevel::High,
            detail: "DMARC failed".to_owned(),
        }],
        mismatched_links: vec![MismatchedLink {
            display_text: "https://paypal.com".to_owned(),
            href: "https://evil.example".to_owned(),
            display_host: "paypal.com".to_owned(),
            target_host: "evil.example".to_owned(),
        }],
        blocked_tracker_count: 2,
        tracker_hosts: vec!["track.example.com".to_owned()],
        applied_policy: None,
        policy_domain: None,
    };
    let val = serde_json::to_value(&report).expect("serialize report");
    assert_eq!(val["auth"]["spf"], "softfail");
    assert_eq!(val["auth"]["dkim"], "pass");
    assert_eq!(val["auth"]["dmarc"], "fail");
    assert_eq!(val["risk_level"], "high");
    assert_eq!(val["signals"][0]["kind"], "dmarc_fail");
    assert_eq!(val["signals"][0]["severity"], "high");
    assert_eq!(val["mismatched_links"][0]["display_host"], "paypal.com");
    assert_eq!(val["blocked_tracker_count"], 2);
    assert_eq!(val["tracker_hosts"][0], "track.example.com");

    let roundtrip: MessageSecurityReport = serde_json::from_value(val).expect("deserialize report");
    assert_eq!(roundtrip, report);
}

#[test]
fn normalizes_policy_domains_and_rejects_invalid_inputs() {
    assert_eq!(
        normalize_policy_domain("  Stripe.COM. ").unwrap(),
        "stripe.com"
    );
    assert_eq!(
        normalize_policy_domain("billing@mail.Partner.CO.UK").unwrap(),
        "mail.partner.co.uk"
    );
    assert_eq!(
        normalize_policy_domain("Support <support@sub-1.example.org>").unwrap(),
        "sub-1.example.org"
    );
    assert_eq!(
        normalize_policy_domain(".example.com.").unwrap(),
        "example.com"
    );

    for invalid in [
        "",
        "   ",
        "localhost",
        "com",
        "*.example.com",
        "https://example.com",
        "example.com/path",
        "example.com:443",
        "bad domain.com",
        "192.168.1.1",
        "[::1]",
        "-bad.example.com",
        "bad-.example.com",
        "a..b.com",
        "user@",
        "@",
        "foo.123",
    ] {
        assert!(
            normalize_policy_domain(invalid).is_err(),
            "expected '{invalid}' to be rejected"
        );
    }
}

#[test]
fn computes_domain_lookup_candidates_without_public_suffixes() {
    assert_eq!(
        domain_lookup_candidates("a.b.partner.com"),
        vec!["a.b.partner.com", "b.partner.com", "partner.com"]
    );
    assert_eq!(
        domain_lookup_candidates("mail.corp.com.cn"),
        vec!["mail.corp.com.cn", "corp.com.cn"]
    );
    assert_eq!(domain_lookup_candidates("stripe.com"), vec!["stripe.com"]);
}

#[test]
fn trusted_policy_suppresses_benign_reply_to_and_display_noise() {
    let mut report = analyze_message_security(&SecurityAnalysisInput {
        auth: EmailAuthResults {
            spf: AuthCheckStatus::Pass,
            dkim: AuthCheckStatus::Pass,
            dmarc: AuthCheckStatus::Pass,
        },
        from_name: Some("Partner Billing"),
        from_addr: "billing@partner.com",
        reply_to: Some("support@partner-helpdesk.io"),
        ..Default::default()
    });
    assert_eq!(report.risk_level, SecurityRiskLevel::Caution);
    assert!(
        report
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::ReplyToMismatch)
    );

    let trusted = DomainTrustPolicy {
        domain: "partner.com".to_owned(),
        level: DomainTrustLevel::Trusted,
        note: "Official partner".to_owned(),
        created_at_ts: 100,
        updated_at_ts: 100,
    };
    apply_domain_trust_policy(&mut report, Some(&trusted));
    assert_eq!(report.applied_policy, Some(DomainTrustLevel::Trusted));
    assert_eq!(report.policy_domain.as_deref(), Some("partner.com"));
    assert_eq!(report.risk_level, SecurityRiskLevel::None);
    assert!(report.signals.is_empty());
}

#[test]
fn trusted_policy_never_suppresses_hard_phishing_or_auth_failures() {
    let trusted = DomainTrustPolicy {
        domain: "stripe.com".to_owned(),
        level: DomainTrustLevel::Trusted,
        note: "Verified partner".to_owned(),
        created_at_ts: 100,
        updated_at_ts: 100,
    };

    // 1. DMARC fail must NEVER be suppressed
    let mut dmarc_report = analyze_message_security(&SecurityAnalysisInput {
        auth: EmailAuthResults {
            spf: AuthCheckStatus::Pass,
            dkim: AuthCheckStatus::Pass,
            dmarc: AuthCheckStatus::Fail,
        },
        from_addr: "billing@stripe.com",
        ..Default::default()
    });
    apply_domain_trust_policy(&mut dmarc_report, Some(&trusted));
    assert_eq!(dmarc_report.risk_level, SecurityRiskLevel::High);
    assert!(
        dmarc_report
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::DmarcFail)
    );

    // 2. Single SPF fail must NEVER be suppressed
    let mut spf_report = analyze_message_security(&SecurityAnalysisInput {
        auth: EmailAuthResults {
            spf: AuthCheckStatus::Fail,
            dkim: AuthCheckStatus::Pass,
            dmarc: AuthCheckStatus::Pass,
        },
        from_addr: "billing@stripe.com",
        ..Default::default()
    });
    apply_domain_trust_policy(&mut spf_report, Some(&trusted));
    assert_eq!(spf_report.risk_level, SecurityRiskLevel::Caution);
    assert!(
        spf_report
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::SpfFail)
    );

    // 3. Single DKIM fail must NEVER be suppressed
    let mut dkim_report = analyze_message_security(&SecurityAnalysisInput {
        auth: EmailAuthResults {
            spf: AuthCheckStatus::Pass,
            dkim: AuthCheckStatus::Fail,
            dmarc: AuthCheckStatus::Pass,
        },
        from_addr: "billing@stripe.com",
        ..Default::default()
    });
    apply_domain_trust_policy(&mut dkim_report, Some(&trusted));
    assert_eq!(dkim_report.risk_level, SecurityRiskLevel::Caution);
    assert!(
        dkim_report
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::DkimFail)
    );

    // 4. Punycode / homograph must NEVER be suppressed
    let mut idn_report = analyze_message_security(&SecurityAnalysisInput {
        from_addr: "billing@stripe.com",
        html_body: Some(r#"<a href="https://xn--pypal-4ve.com/login">Verify</a>"#),
        ..Default::default()
    });
    apply_domain_trust_policy(&mut idn_report, Some(&trusted));
    assert_eq!(idn_report.risk_level, SecurityRiskLevel::High);
    assert!(
        idn_report
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::PunycodeOrHomograph)
    );

    // 5. Deceptive mismatched link must NEVER be suppressed
    let mut link_report = analyze_message_security(&SecurityAnalysisInput {
        from_addr: "billing@stripe.com",
        html_body: Some(r#"<a href="https://evil.example/steal">https://stripe.com/pay</a>"#),
        ..Default::default()
    });
    apply_domain_trust_policy(&mut link_report, Some(&trusted));
    assert_eq!(link_report.risk_level, SecurityRiskLevel::High);
    assert!(
        link_report
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::MismatchedLinks)
    );
}

#[test]
fn suspicious_and_blocked_policies_elevate_risk_and_record_signal() {
    let mut clean = analyze_message_security(&SecurityAnalysisInput {
        auth: EmailAuthResults {
            spf: AuthCheckStatus::Pass,
            dkim: AuthCheckStatus::Pass,
            dmarc: AuthCheckStatus::Pass,
        },
        from_addr: "alerts@sketchy.example",
        ..Default::default()
    });
    assert_eq!(clean.risk_level, SecurityRiskLevel::None);

    let suspicious = DomainTrustPolicy {
        domain: "sketchy.example".to_owned(),
        level: DomainTrustLevel::Suspicious,
        note: "Repeated cold outreach".to_owned(),
        created_at_ts: 100,
        updated_at_ts: 100,
    };
    apply_domain_trust_policy(&mut clean, Some(&suspicious));
    assert_eq!(clean.risk_level, SecurityRiskLevel::Caution);
    assert_eq!(clean.applied_policy, Some(DomainTrustLevel::Suspicious));
    assert!(
        clean
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::DomainPolicySuspicious)
    );

    let blocked = DomainTrustPolicy {
        domain: "sketchy.example".to_owned(),
        level: DomainTrustLevel::Blocked,
        note: "Confirmed spammer".to_owned(),
        created_at_ts: 100,
        updated_at_ts: 200,
    };
    apply_domain_trust_policy(&mut clean, Some(&blocked));
    assert_eq!(clean.risk_level, SecurityRiskLevel::High);
    assert_eq!(clean.applied_policy, Some(DomainTrustLevel::Blocked));
    assert!(
        !clean
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::DomainPolicySuspicious)
    );
    assert!(
        clean
            .signals
            .iter()
            .any(|s| s.kind == SecuritySignalKind::DomainPolicyBlocked)
    );
}

#[test]
fn normalize_policy_domain_rejects_bare_multipart_public_suffixes() {
    for suffix in [
        "co.uk",
        "com.cn",
        "co.jp",
        "COM.AU",
        "org.uk",
        "edu.cn",
        "com.hk",
        "com.tw",
        "billing@co.uk",
        "alerts@com.cn",
    ] {
        assert!(
            normalize_policy_domain(suffix).is_err(),
            "Expected bare public suffix '{suffix}' to be rejected"
        );
    }

    assert_eq!(
        normalize_policy_domain("partner.co.uk").unwrap(),
        "partner.co.uk"
    );
    assert_eq!(
        normalize_policy_domain("mail.partner.com.cn").unwrap(),
        "mail.partner.com.cn"
    );
    assert_eq!(
        normalize_policy_domain("billing@shop.co.jp").unwrap(),
        "shop.co.jp"
    );
}

#[test]
fn normalize_policy_domain_handles_utf8_idn_and_rfc5322_display_names() {
    // UTF-8 IDN domains and email addresses normalize to Punycode ASCII
    assert_eq!(
        normalize_policy_domain("bücher.de").unwrap(),
        "xn--bcher-kva.de"
    );
    assert_eq!(
        normalize_policy_domain("alerts@bücher.de").unwrap(),
        "xn--bcher-kva.de"
    );
    assert_eq!(
        normalize_policy_domain("测试.中国").unwrap(),
        "xn--0zwm56d.xn--fiqs8s"
    );
    assert_eq!(
        normalize_policy_domain("mail.bücher.de").unwrap(),
        "mail.xn--bcher-kva.de"
    );

    // RFC 5322 display names containing ':', '/', '?', '#', '*' are allowed when host is clean
    assert_eq!(
        normalize_policy_domain("\"Support: Billing / APAC\" <billing@partner.example.com>")
            .unwrap(),
        "partner.example.com"
    );
    assert_eq!(
        normalize_policy_domain("Alert #42 *Urgent* ? <notify@bücher.de>").unwrap(),
        "xn--bcher-kva.de"
    );

    // URLs with schemes, paths, ports, or wildcards in the host are still rejected
    for bad in [
        "https://example.com",
        "https://user@example.com/path",
        "example.com/path",
        "example.com:8443",
        "*.example.com",
        "user@example.com:8443",
        "user@example.com/path",
    ] {
        assert!(
            normalize_policy_domain(bad).is_err(),
            "Expected invalid domain/URL '{bad}' to be rejected"
        );
    }
}
