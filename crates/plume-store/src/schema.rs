use rusqlite::Connection;

pub const SCHEMA_SQL: &str = r#"
CREATE TABLE IF NOT EXISTS schema_version (
    version INTEGER PRIMARY KEY
);

CREATE TABLE IF NOT EXISTS accounts (
    id TEXT PRIMARY KEY,
    config_json TEXT NOT NULL,
    state TEXT NOT NULL DEFAULT 'idle',
    last_sync_ts INTEGER,
    last_error TEXT,
    created_at_ts INTEGER NOT NULL,
    updated_at_ts INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS folders (
    account_id TEXT NOT NULL,
    path TEXT NOT NULL,
    display_name TEXT NOT NULL,
    special_use TEXT NOT NULL,
    uid_validity INTEGER,
    highest_uid INTEGER NOT NULL DEFAULT 0,
    unread_count INTEGER NOT NULL DEFAULT 0,
    total_count INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (account_id, path),
    FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS messages (
    id TEXT PRIMARY KEY,
    account_id TEXT NOT NULL,
    folder_path TEXT NOT NULL,
    uid INTEGER NOT NULL,
    message_id_header TEXT,
    thread_id TEXT NOT NULL,
    in_reply_to TEXT,
    references_json TEXT NOT NULL DEFAULT '[]',
    subject TEXT NOT NULL,
    from_name TEXT,
    from_addr TEXT NOT NULL,
    to_json TEXT NOT NULL DEFAULT '[]',
    cc_json TEXT NOT NULL DEFAULT '[]',
    date_ts INTEGER NOT NULL,
    snippet TEXT NOT NULL DEFAULT '',
    is_read INTEGER NOT NULL DEFAULT 0,
    is_starred INTEGER NOT NULL DEFAULT 0,
    is_pinned INTEGER NOT NULL DEFAULT 0,
    is_draft INTEGER NOT NULL DEFAULT 0,
    has_attachments INTEGER NOT NULL DEFAULT 0,
    needs_reply INTEGER NOT NULL DEFAULT 0,
    snooze_until_ts INTEGER,
    follow_up_at_ts INTEGER,
    otp_code TEXT,
    otp_service TEXT,
    mail_category TEXT NOT NULL DEFAULT 'primary',
    category_source TEXT NOT NULL DEFAULT 'rule',
    is_automated INTEGER NOT NULL DEFAULT 0,
    list_unsubscribe_url TEXT,
    list_unsubscribe_mailto TEXT,
    list_unsubscribe_post INTEGER NOT NULL DEFAULT 0,
    auth_spf TEXT,
    auth_dkim TEXT,
    auth_dmarc TEXT,
    reply_to_addr TEXT,
    security_risk_level TEXT NOT NULL DEFAULT 'none',
    raw_size INTEGER NOT NULL DEFAULT 0,
    UNIQUE(account_id, folder_path, uid),
    FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_messages_account_folder_date
    ON messages(account_id, folder_path, date_ts DESC);
CREATE INDEX IF NOT EXISTS idx_messages_date ON messages(date_ts DESC);
CREATE INDEX IF NOT EXISTS idx_messages_thread ON messages(thread_id, date_ts ASC);
CREATE INDEX IF NOT EXISTS idx_messages_snooze ON messages(snooze_until_ts);
CREATE INDEX IF NOT EXISTS idx_messages_otp ON messages(otp_code, date_ts DESC);

CREATE TABLE IF NOT EXISTS message_bodies (
    account_id TEXT NOT NULL,
    message_id_key TEXT NOT NULL,
    text_body TEXT NOT NULL,
    html_body TEXT,
    attachments_json TEXT NOT NULL DEFAULT '[]',
    cached_at_ts INTEGER NOT NULL,
    PRIMARY KEY (account_id, message_id_key)
);

CREATE TABLE IF NOT EXISTS message_attachments (
    message_id TEXT NOT NULL,
    account_id TEXT NOT NULL,
    part_id TEXT NOT NULL,
    filename TEXT NOT NULL,
    content_type TEXT NOT NULL,
    size_bytes INTEGER NOT NULL DEFAULT 0,
    category TEXT NOT NULL DEFAULT 'other',
    is_inline INTEGER NOT NULL DEFAULT 0,
    sender_name TEXT,
    sender_addr TEXT NOT NULL,
    subject TEXT NOT NULL,
    message_date_ts INTEGER NOT NULL,
    PRIMARY KEY (message_id, part_id),
    FOREIGN KEY (message_id) REFERENCES messages(id) ON DELETE CASCADE,
    FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_message_attachments_inline_date
    ON message_attachments(is_inline, message_date_ts DESC);
CREATE INDEX IF NOT EXISTS idx_message_attachments_category_inline_date
    ON message_attachments(category, is_inline, message_date_ts DESC);
CREATE INDEX IF NOT EXISTS idx_message_attachments_account_inline_date
    ON message_attachments(account_id, is_inline, message_date_ts DESC);

CREATE VIRTUAL TABLE IF NOT EXISTS messages_fts USING fts5(
    message_id UNINDEXED,
    account_id UNINDEXED,
    subject,
    from_name,
    from_addr,
    snippet,
    text_body,
    tokenize='trigram'
);

CREATE TABLE IF NOT EXISTS outbox (
    id TEXT PRIMARY KEY,
    idempotency_key TEXT NOT NULL UNIQUE,
    account_id TEXT NOT NULL,
    payload_json TEXT NOT NULL,
    status TEXT NOT NULL,
    undo_until_ts INTEGER,
    send_at_ts INTEGER,
    attempts INTEGER NOT NULL DEFAULT 0,
    last_error TEXT,
    created_at_ts INTEGER NOT NULL,
    updated_at_ts INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_outbox_status ON outbox(status, undo_until_ts, send_at_ts);

CREATE TABLE IF NOT EXISTS trusted_senders (
    sender_addr TEXT PRIMARY KEY,
    added_at_ts INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS sender_preferences (
    sender_addr TEXT PRIMARY KEY,
    auto_translate INTEGER,
    display_mode TEXT,
    engine TEXT,
    force_light_paper INTEGER,
    default_category TEXT,
    is_vip INTEGER,
    unsubscribed_at_ts INTEGER,
    updated_at_ts INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS temp_aliases (
    id TEXT PRIMARY KEY,
    address TEXT NOT NULL UNIQUE,
    domain TEXT NOT NULL,
    note TEXT,
    expires_at_ts INTEGER NOT NULL,
    created_at_ts INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS temp_messages (
    id TEXT PRIMARY KEY,
    alias_id TEXT NOT NULL,
    from_addr TEXT NOT NULL,
    subject TEXT NOT NULL,
    text_body TEXT NOT NULL,
    html_body TEXT,
    otp_code TEXT,
    received_at_ts INTEGER NOT NULL,
    FOREIGN KEY (alias_id) REFERENCES temp_aliases(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS ai_cache (
    cache_key TEXT PRIMARY KEY,
    kind TEXT NOT NULL,
    content_json TEXT NOT NULL,
    created_at_ts INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS kv_settings (
    key TEXT PRIMARY KEY,
    value_json TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS mail_rules (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    enabled INTEGER NOT NULL DEFAULT 1,
    account_id TEXT,
    match_mode TEXT NOT NULL DEFAULT 'all',
    conditions_json TEXT NOT NULL,
    actions_json TEXT NOT NULL,
    stop_processing INTEGER NOT NULL DEFAULT 0,
    priority INTEGER NOT NULL DEFAULT 100,
    hit_count INTEGER NOT NULL DEFAULT 0,
    last_hit_ts INTEGER,
    created_at_ts INTEGER NOT NULL,
    updated_at_ts INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_mail_rules_enabled_priority
    ON mail_rules(enabled, priority ASC, created_at_ts ASC);

CREATE TABLE IF NOT EXISTS saved_searches (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    query TEXT NOT NULL,
    icon TEXT NOT NULL DEFAULT 'bookmark.fill',
    color TEXT NOT NULL DEFAULT 'indigo',
    position INTEGER NOT NULL DEFAULT 0,
    created_at_ts INTEGER NOT NULL,
    updated_at_ts INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_saved_searches_position
    ON saved_searches(position ASC, created_at_ts ASC);

CREATE TABLE IF NOT EXISTS reply_templates (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    shortcut TEXT NOT NULL DEFAULT '',
    body TEXT NOT NULL,
    usage_count INTEGER NOT NULL DEFAULT 0,
    created_at_ts INTEGER NOT NULL,
    updated_at_ts INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_reply_templates_usage
    ON reply_templates(usage_count DESC, updated_at_ts DESC);

CREATE TABLE IF NOT EXISTS labels (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL UNIQUE COLLATE NOCASE,
    color TEXT NOT NULL DEFAULT 'indigo',
    position INTEGER NOT NULL DEFAULT 0,
    created_at_ts INTEGER NOT NULL,
    updated_at_ts INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS message_labels (
    message_id TEXT NOT NULL,
    label_id TEXT NOT NULL,
    created_at_ts INTEGER NOT NULL,
    PRIMARY KEY (message_id, label_id),
    FOREIGN KEY (message_id) REFERENCES messages(id) ON DELETE CASCADE,
    FOREIGN KEY (label_id) REFERENCES labels(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_message_labels_label_msg
    ON message_labels(label_id, message_id);

CREATE TABLE IF NOT EXISTS muted_threads (
    thread_id TEXT PRIMARY KEY,
    muted_at_ts INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS pending_mutations (
    id TEXT PRIMARY KEY,
    account_id TEXT NOT NULL,
    message_id TEXT NOT NULL,
    folder_path TEXT NOT NULL,
    uid INTEGER NOT NULL,
    subject TEXT NOT NULL DEFAULT '',
    kind TEXT NOT NULL,
    payload_json TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'pending',
    attempts INTEGER NOT NULL DEFAULT 0,
    max_attempts INTEGER NOT NULL DEFAULT 8,
    next_retry_ts INTEGER,
    last_error TEXT,
    created_at_ts INTEGER NOT NULL,
    updated_at_ts INTEGER NOT NULL,
    FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_pending_mutations_status_retry
    ON pending_mutations(status, next_retry_ts);
CREATE INDEX IF NOT EXISTS idx_pending_mutations_account_msg
    ON pending_mutations(account_id, message_id);

CREATE TABLE IF NOT EXISTS domain_policies (
    domain TEXT PRIMARY KEY,
    level TEXT NOT NULL,
    note TEXT NOT NULL DEFAULT '',
    created_at_ts INTEGER NOT NULL,
    updated_at_ts INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_domain_policies_level_updated
    ON domain_policies(level, updated_at_ts DESC, domain ASC);

CREATE TABLE IF NOT EXISTS message_tracker_stats (
    message_id TEXT PRIMARY KEY,
    account_id TEXT NOT NULL,
    blocked_count INTEGER NOT NULL,
    tracker_hosts_json TEXT NOT NULL,
    scanned_at_ts INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_message_tracker_stats_scanned
    ON message_tracker_stats(scanned_at_ts DESC);

CREATE TABLE IF NOT EXISTS sender_screener_decisions (
    sender_address TEXT PRIMARY KEY,
    decision TEXT NOT NULL,
    display_name TEXT NOT NULL DEFAULT '',
    decided_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_sender_screener_decision
    ON sender_screener_decisions(decision, decided_at DESC);

CREATE TABLE IF NOT EXISTS retention_policies (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    enabled INTEGER NOT NULL DEFAULT 0,
    scope_kind TEXT NOT NULL,
    scope_value TEXT NOT NULL DEFAULT '',
    older_than_days INTEGER NOT NULL,
    only_if_read INTEGER NOT NULL DEFAULT 1,
    exclude_starred INTEGER NOT NULL DEFAULT 1,
    exclude_pinned INTEGER NOT NULL DEFAULT 1,
    exclude_vip INTEGER NOT NULL DEFAULT 1,
    action TEXT NOT NULL,
    last_run_ts INTEGER,
    last_matched_count INTEGER NOT NULL DEFAULT 0,
    created_at_ts INTEGER NOT NULL,
    updated_at_ts INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_retention_policies_enabled
    ON retention_policies(enabled, updated_at_ts DESC);

CREATE TABLE IF NOT EXISTS account_out_of_office (
    account_id TEXT PRIMARY KEY,
    config_json TEXT NOT NULL,
    updated_at_ts INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS ooo_reply_log (
    account_id TEXT NOT NULL,
    sender_addr TEXT NOT NULL,
    last_replied_ts INTEGER NOT NULL,
    PRIMARY KEY (account_id, sender_addr)
);

CREATE TABLE IF NOT EXISTS recurring_schedules (
    id TEXT PRIMARY KEY,
    account_id TEXT NOT NULL,
    title TEXT NOT NULL,
    to_json TEXT NOT NULL,
    cc_json TEXT NOT NULL DEFAULT '[]',
    bcc_json TEXT NOT NULL DEFAULT '[]',
    subject TEXT NOT NULL,
    text_body TEXT NOT NULL DEFAULT '',
    cadence TEXT NOT NULL,
    hour INTEGER NOT NULL,
    minute INTEGER NOT NULL,
    tz_offset_minutes INTEGER NOT NULL DEFAULT 0,
    weekday INTEGER,
    day_of_month INTEGER,
    enabled INTEGER NOT NULL DEFAULT 1,
    next_run_ts INTEGER,
    end_at_ts INTEGER,
    max_runs INTEGER,
    run_count INTEGER NOT NULL DEFAULT 0,
    last_run_ts INTEGER,
    last_outbox_id TEXT,
    created_at_ts INTEGER NOT NULL,
    updated_at_ts INTEGER NOT NULL,
    FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_recurring_schedules_due
    ON recurring_schedules(enabled, next_run_ts);

CREATE TABLE IF NOT EXISTS recurring_runs (
    id TEXT PRIMARY KEY,
    schedule_id TEXT NOT NULL,
    scheduled_for_ts INTEGER NOT NULL,
    outbox_id TEXT,
    status TEXT NOT NULL,
    created_at_ts INTEGER NOT NULL,
    FOREIGN KEY (schedule_id) REFERENCES recurring_schedules(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_recurring_runs_schedule
    ON recurring_runs(schedule_id, created_at_ts DESC);

CREATE TABLE IF NOT EXISTS rule_execution_logs (
    id TEXT PRIMARY KEY,
    rule_id TEXT NOT NULL,
    rule_name TEXT NOT NULL,
    message_id TEXT NOT NULL,
    account_id TEXT NOT NULL,
    message_subject TEXT NOT NULL DEFAULT '',
    from_addr TEXT NOT NULL DEFAULT '',
    actions_summary TEXT NOT NULL DEFAULT '',
    trigger_source TEXT NOT NULL DEFAULT 'auto_sync',
    executed_at_ts INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_rule_exec_logs_ts
    ON rule_execution_logs(executed_at_ts DESC);
CREATE INDEX IF NOT EXISTS idx_rule_exec_logs_rule
    ON rule_execution_logs(rule_id, executed_at_ts DESC);

CREATE TABLE IF NOT EXISTS ai_telemetry_traces (
    id TEXT PRIMARY KEY,
    timestamp_ts INTEGER NOT NULL,
    scenario TEXT NOT NULL,
    model TEXT NOT NULL,
    protocol TEXT NOT NULL,
    sse_fallback INTEGER NOT NULL DEFAULT 0,
    reasoning_chunks INTEGER NOT NULL DEFAULT 0,
    latency_ms INTEGER NOT NULL DEFAULT 0,
    input_tokens INTEGER,
    output_tokens INTEGER,
    reasoning_tokens INTEGER,
    ok INTEGER NOT NULL DEFAULT 1,
    error_summary TEXT
);

CREATE INDEX IF NOT EXISTS idx_ai_telemetry_traces_ts
    ON ai_telemetry_traces(timestamp_ts DESC);

CREATE TABLE IF NOT EXISTS translation_glossary (
    id TEXT PRIMARY KEY,
    source_term TEXT NOT NULL,
    source_norm TEXT NOT NULL UNIQUE,
    target_term TEXT NOT NULL DEFAULT '',
    preserve_original INTEGER NOT NULL DEFAULT 0,
    note TEXT NOT NULL DEFAULT '',
    domain TEXT NOT NULL DEFAULT 'general',
    is_enabled INTEGER NOT NULL DEFAULT 1,
    created_at_ts INTEGER NOT NULL,
    updated_at_ts INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_translation_glossary_enabled
    ON translation_glossary(is_enabled, updated_at_ts DESC);
"#;

fn has_column(conn: &Connection, table: &str, column: &str) -> rusqlite::Result<bool> {
    let mut stmt = conn.prepare(&format!("PRAGMA table_info({table})"))?;
    let mut rows = stmt.query([])?;
    while let Some(row) = rows.next()? {
        let name: String = row.get(1)?;
        if name.eq_ignore_ascii_case(column) {
            return Ok(true);
        }
    }
    Ok(false)
}

pub fn register_unicode_helpers(conn: &Connection) -> rusqlite::Result<()> {
    use rusqlite::functions::FunctionFlags;
    use rusqlite::types::ValueRef;

    conn.create_scalar_function(
        "unicode_lower",
        1,
        FunctionFlags::SQLITE_UTF8 | FunctionFlags::SQLITE_DETERMINISTIC,
        |ctx| match ctx.get_raw(0) {
            ValueRef::Null => Ok(None::<String>),
            ValueRef::Text(b) => Ok(Some(String::from_utf8_lossy(b).to_lowercase())),
            ValueRef::Integer(i) => Ok(Some(i.to_string())),
            ValueRef::Real(f) => Ok(Some(f.to_string())),
            ValueRef::Blob(b) => Ok(Some(String::from_utf8_lossy(b).to_lowercase())),
        },
    )?;
    conn.create_collation("UNICODE_NOCASE", |a, b| {
        a.to_lowercase().cmp(&b.to_lowercase())
    })?;
    Ok(())
}

pub fn initialize_schema(conn: &Connection) -> rusqlite::Result<()> {
    register_unicode_helpers(conn)?;
    conn.execute_batch(
        "PRAGMA journal_mode = WAL;
         PRAGMA foreign_keys = ON;
         PRAGMA synchronous = NORMAL;
         PRAGMA busy_timeout = 5000;",
    )?;
    conn.execute_batch(SCHEMA_SQL)?;

    // Idempotent column migrations for existing databases
    if !has_column(conn, "messages", "mail_category")? {
        conn.execute(
            "ALTER TABLE messages ADD COLUMN mail_category TEXT NOT NULL DEFAULT 'primary'",
            [],
        )?;
    }
    if !has_column(conn, "messages", "category_source")? {
        conn.execute(
            "ALTER TABLE messages ADD COLUMN category_source TEXT NOT NULL DEFAULT 'rule'",
            [],
        )?;
    }
    if !has_column(conn, "sender_preferences", "default_category")? {
        conn.execute(
            "ALTER TABLE sender_preferences ADD COLUMN default_category TEXT",
            [],
        )?;
    }
    if !has_column(conn, "sender_preferences", "is_vip")? {
        conn.execute(
            "ALTER TABLE sender_preferences ADD COLUMN is_vip INTEGER",
            [],
        )?;
    }
    if !has_column(conn, "messages", "is_automated")? {
        conn.execute(
            "ALTER TABLE messages ADD COLUMN is_automated INTEGER NOT NULL DEFAULT 0",
            [],
        )?;
    }
    if !has_column(conn, "messages", "list_unsubscribe_url")? {
        conn.execute(
            "ALTER TABLE messages ADD COLUMN list_unsubscribe_url TEXT",
            [],
        )?;
    }
    if !has_column(conn, "messages", "list_unsubscribe_mailto")? {
        conn.execute(
            "ALTER TABLE messages ADD COLUMN list_unsubscribe_mailto TEXT",
            [],
        )?;
    }
    if !has_column(conn, "messages", "list_unsubscribe_post")? {
        conn.execute(
            "ALTER TABLE messages ADD COLUMN list_unsubscribe_post INTEGER NOT NULL DEFAULT 0",
            [],
        )?;
    }
    if !has_column(conn, "sender_preferences", "unsubscribed_at_ts")? {
        conn.execute(
            "ALTER TABLE sender_preferences ADD COLUMN unsubscribed_at_ts INTEGER",
            [],
        )?;
    }
    if !has_column(conn, "messages", "auth_spf")? {
        conn.execute("ALTER TABLE messages ADD COLUMN auth_spf TEXT", [])?;
    }
    if !has_column(conn, "messages", "auth_dkim")? {
        conn.execute("ALTER TABLE messages ADD COLUMN auth_dkim TEXT", [])?;
    }
    if !has_column(conn, "messages", "auth_dmarc")? {
        conn.execute("ALTER TABLE messages ADD COLUMN auth_dmarc TEXT", [])?;
    }
    if !has_column(conn, "messages", "reply_to_addr")? {
        conn.execute("ALTER TABLE messages ADD COLUMN reply_to_addr TEXT", [])?;
    }
    if !has_column(conn, "messages", "security_risk_level")? {
        conn.execute(
            "ALTER TABLE messages ADD COLUMN security_risk_level TEXT NOT NULL DEFAULT 'none'",
            [],
        )?;
    }
    if !has_column(conn, "messages", "is_pinned")? {
        conn.execute(
            "ALTER TABLE messages ADD COLUMN is_pinned INTEGER NOT NULL DEFAULT 0",
            [],
        )?;
    }

    conn.execute(
        "CREATE INDEX IF NOT EXISTS idx_messages_category ON messages(folder_path, mail_category, date_ts DESC)",
        [],
    )?;
    conn.execute(
        "INSERT OR IGNORE INTO schema_version(version) VALUES (1)",
        [],
    )?;
    conn.execute(
        "INSERT OR IGNORE INTO schema_version(version) VALUES (2)",
        [],
    )?;
    conn.execute(
        "INSERT OR IGNORE INTO schema_version(version) VALUES (3)",
        [],
    )?;
    conn.execute(
        "INSERT OR IGNORE INTO schema_version(version) VALUES (4)",
        [],
    )?;
    conn.execute(
        "INSERT OR IGNORE INTO schema_version(version) VALUES (5)",
        [],
    )?;
    conn.execute(
        "INSERT OR IGNORE INTO schema_version(version) VALUES (6)",
        [],
    )?;
    conn.execute(
        "INSERT OR IGNORE INTO schema_version(version) VALUES (7)",
        [],
    )?;
    conn.execute(
        "INSERT OR IGNORE INTO schema_version(version) VALUES (8)",
        [],
    )?;
    conn.execute(
        "INSERT OR IGNORE INTO schema_version(version) VALUES (9)",
        [],
    )?;
    conn.execute(
        "INSERT OR IGNORE INTO schema_version(version) VALUES (10)",
        [],
    )?;
    conn.execute(
        "INSERT OR IGNORE INTO schema_version(version) VALUES (11)",
        [],
    )?;
    conn.execute(
        "INSERT OR IGNORE INTO schema_version(version) VALUES (12)",
        [],
    )?;
    conn.execute(
        "INSERT OR IGNORE INTO schema_version(version) VALUES (13)",
        [],
    )?;
    conn.execute(
        "INSERT OR IGNORE INTO schema_version(version) VALUES (14)",
        [],
    )?;
    conn.execute(
        "INSERT OR IGNORE INTO schema_version(version) VALUES (15)",
        [],
    )?;
    conn.execute(
        "INSERT OR IGNORE INTO schema_version(version) VALUES (16)",
        [],
    )?;

    // Idempotent cleanup of previously indexed non-user protocol metadata parts
    // (such as Gmail's hidden `text/vnd.google.email-reaction+json` emoji reactions).
    let mut affected_stmt = conn.prepare(
        "SELECT DISTINCT message_id FROM message_attachments
         WHERE lower(trim(content_type)) IN (
             'text/vnd.google.email-reaction+json',
             'application/vnd.google.email-reaction+json'
         )
         OR (
             lower(trim(filename)) IN ('', 'attachment.bin')
             AND lower(trim(content_type)) IN (
                 'message/delivery-status',
                 'message/disposition-notification',
                 'message/feedback-report',
                 'text/rfc822-headers'
             )
         )",
    )?;
    let affected_ids: Vec<String> = affected_stmt
        .query_map([], |r| r.get(0))?
        .collect::<rusqlite::Result<Vec<_>>>()?;
    drop(affected_stmt);

    if !affected_ids.is_empty() {
        conn.execute(
            "DELETE FROM message_attachments
             WHERE lower(trim(content_type)) IN (
                 'text/vnd.google.email-reaction+json',
                 'application/vnd.google.email-reaction+json'
             )
             OR (
                 lower(trim(filename)) IN ('', 'attachment.bin')
                 AND lower(trim(content_type)) IN (
                     'message/delivery-status',
                     'message/disposition-notification',
                     'message/feedback-report',
                     'text/rfc822-headers'
                 )
             )",
            [],
        )?;
        for mid in affected_ids {
            conn.execute(
                "UPDATE messages
                 SET has_attachments = CASE
                     WHEN EXISTS (SELECT 1 FROM message_attachments WHERE message_id = ?1) THEN 1
                     ELSE 0
                 END
                 WHERE id = ?1",
                [mid],
            )?;
        }
    }

    Ok(())
}
