use super::*;

#[test]
fn app_settings_defaults_to_system_language() {
    let settings = AppSettings::default();
    assert_eq!(settings.language, "system");
    assert!(settings.imap_idle_enabled);
    assert_eq!(settings.background_sync_interval_secs, 60);
}

#[test]
fn app_settings_legacy_json_defaults_language_to_system() {
    let legacy_json = r#"{
        "block_remote_images": true,
        "default_undo_window_secs": 5,
        "auto_copy_otp": false,
        "notifications_enabled": true,
        "temp_mail_domain": "temp.plume.local"
    }"#;
    let decoded: AppSettings = serde_json::from_str(legacy_json).expect("decode legacy json");
    assert_eq!(decoded.language, "system");
    assert!(decoded.imap_idle_enabled);
    assert_eq!(decoded.background_sync_interval_secs, 60);
}

#[test]
fn mail_category_serde_and_default() {
    assert_eq!(MailCategory::default(), MailCategory::Primary);
    for (cat, expected) in [
        (MailCategory::Primary, "\"primary\""),
        (MailCategory::Promotions, "\"promotions\""),
        (MailCategory::Newsletters, "\"newsletters\""),
        (MailCategory::Updates, "\"updates\""),
    ] {
        let s = serde_json::to_string(&cat).unwrap();
        assert_eq!(s, expected);
        let back: MailCategory = serde_json::from_str(&s).unwrap();
        assert_eq!(back, cat);
    }
}

#[test]
fn message_summary_legacy_json_defaults_category_and_source() {
    let legacy_json = r#"{
        "id": "acc:INBOX:1",
        "account_id": "acc",
        "folder_path": "INBOX",
        "uid": 1,
        "message_id_header": null,
        "thread_id": "t1",
        "subject": "Hello",
        "from": {"name": "Alice", "address": "alice@example.com"},
        "to": [],
        "date_ts": 1700000000,
        "snippet": "Hi",
        "is_read": false,
        "is_starred": false,
        "is_draft": false,
        "has_attachments": false,
        "needs_reply": false,
        "snooze_until_ts": null,
        "follow_up_at_ts": null,
        "otp_code": null,
        "otp_service": null
    }"#;
    let decoded: MessageSummary = serde_json::from_str(legacy_json).expect("decode legacy summary");
    assert_eq!(decoded.category, MailCategory::Primary);
    assert_eq!(decoded.category_source, "rule");
    assert_eq!(decoded.unsubscribe_url, None);
    assert_eq!(decoded.unsubscribe_mailto, None);
    assert!(!decoded.unsubscribe_one_click);
}

#[test]
fn sender_preference_default_category_and_is_empty() {
    let legacy_json = r#"{
        "sender_addr": "promo@shop.com",
        "updated_at_ts": 100
    }"#;
    let decoded: SenderPreference = serde_json::from_str(legacy_json).expect("decode legacy pref");
    assert_eq!(decoded.default_category, None);
    assert_eq!(decoded.is_vip, None);
    assert_eq!(decoded.unsubscribed_at_ts, None);
    assert!(decoded.is_empty());

    let with_cat = SenderPreference {
        default_category: Some(MailCategory::Promotions),
        ..decoded.clone()
    };
    assert!(!with_cat.is_empty());

    let with_vip = SenderPreference {
        is_vip: Some(true),
        ..decoded.clone()
    };
    assert!(!with_vip.is_empty());

    let with_unsub = SenderPreference {
        unsubscribed_at_ts: Some(1_700_000_000),
        ..decoded
    };
    assert!(!with_unsub.is_empty());
}

#[test]
fn smart_folder_counts_legacy_json_defaults_noise_counts_to_zero() {
    let legacy_json = r#"{
        "unified_inbox": 5,
        "needs_reply": 2,
        "follow_up": 1,
        "snoozed": 0,
        "verification_codes": 1,
        "starred": 1,
        "scheduled": 0,
        "drafts": 1,
        "temp_mail": 0
    }"#;
    let decoded: SmartFolderCounts =
        serde_json::from_str(legacy_json).expect("decode legacy counts");
    assert_eq!(decoded.subscriptions, 0);
    assert_eq!(decoded.attachments, 0);
    assert_eq!(decoded.inbox_primary, 0);
    assert_eq!(decoded.inbox_vip, 0);
    assert_eq!(decoded.inbox_updates, 0);
    assert_eq!(decoded.inbox_promotions, 0);
    assert_eq!(decoded.inbox_newsletters, 0);
    assert_eq!(
        serde_json::to_string(&SmartFolder::Subscriptions).unwrap(),
        "\"subscriptions\""
    );
    assert_eq!(
        serde_json::to_string(&SmartFolder::Attachments).unwrap(),
        "\"attachments\""
    );
}

#[test]
fn account_config_and_info_signature_defaults_to_none_and_round_trips() {
    let legacy_cfg_json = r#"{
        "id": "work",
        "display_name": "Work",
        "email": { "name": "Alice", "address": "alice@example.com" }
    }"#;
    let cfg: AccountConfig = serde_json::from_str(legacy_cfg_json).unwrap();
    assert_eq!(cfg.signature, None);

    let with_sig_json = r#"{
        "id": "work",
        "display_name": "Work",
        "email": { "name": "Alice", "address": "alice@example.com" },
        "signature": "Best regards,\nAlice"
    }"#;
    let cfg_with_sig: AccountConfig = serde_json::from_str(with_sig_json).unwrap();
    assert_eq!(
        cfg_with_sig.signature.as_deref(),
        Some("Best regards,\nAlice")
    );

    let legacy_info_json = r#"{
        "id": "work",
        "display_name": "Work",
        "email": { "name": "Alice", "address": "alice@example.com" },
        "color": "blue",
        "protocol": "imap_smtp",
        "enabled": true,
        "proxy": null,
        "state": "idle",
        "unread_count": 0,
        "last_sync_ts": null,
        "last_error": null
    }"#;
    let info: AccountInfo = serde_json::from_str(legacy_info_json).unwrap();
    assert_eq!(info.signature, None);
}
