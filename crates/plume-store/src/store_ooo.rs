#![forbid(unsafe_code)]

use crate::{Store, StoreResult, ops};
use plume_core::{
    AccountId, OutOfOfficeConfig, OutOfOfficePreviewReport, OutOfOfficeReplyLogEntry,
};

impl Store {
    /// Fetches an account's Out-of-Office configuration (returning a disabled default if unset).
    pub async fn get_ooo_config(&self, account_id: AccountId) -> StoreResult<OutOfOfficeConfig> {
        self.exec(move |conn| ops::get_ooo_config(conn, &account_id))
            .await
    }

    /// Lists all persisted per-account Out-of-Office configurations.
    pub async fn list_ooo_configs(&self) -> StoreResult<Vec<OutOfOfficeConfig>> {
        self.exec(|conn| ops::list_ooo_configs(conn)).await
    }

    /// Validates, normalizes, and persists an account's Out-of-Office configuration.
    pub async fn set_ooo_config(
        &self,
        config: OutOfOfficeConfig,
    ) -> StoreResult<OutOfOfficeConfig> {
        self.exec(move |conn| ops::set_ooo_config(conn, &config))
            .await
    }

    /// Records the timestamp of an Out-of-Office auto-reply sent to `sender_addr`.
    pub async fn record_ooo_reply(
        &self,
        account_id: AccountId,
        sender_addr: String,
        replied_ts: i64,
    ) -> StoreResult<()> {
        self.exec(move |conn| ops::record_ooo_reply(conn, &account_id, &sender_addr, replied_ts))
            .await
    }

    /// Returns the last auto-reply timestamp for `(account_id, sender_addr)`, if any.
    pub async fn get_ooo_reply_ts(
        &self,
        account_id: AccountId,
        sender_addr: String,
    ) -> StoreResult<Option<i64>> {
        self.exec(move |conn| ops::get_ooo_reply_ts(conn, &account_id, &sender_addr))
            .await
    }

    /// Lists persisted Out-of-Office cooldown log entries for an account (newest first).
    pub async fn list_ooo_reply_log(
        &self,
        account_id: AccountId,
        limit: usize,
    ) -> StoreResult<Vec<OutOfOfficeReplyLogEntry>> {
        self.exec(move |conn| ops::list_ooo_reply_log(conn, &account_id, limit))
            .await
    }

    /// Clears a single sender's cooldown entry, or all entries for an account when `sender_addr` is `None`.
    pub async fn clear_ooo_reply_log(
        &self,
        account_id: AccountId,
        sender_addr: Option<String>,
    ) -> StoreResult<usize> {
        self.exec(move |conn| ops::clear_ooo_reply_log(conn, &account_id, sender_addr.as_deref()))
            .await
    }

    /// Returns true if the sender is trusted or marked as VIP (matching `preview_ooo_for_account`).
    pub async fn is_ooo_known_sender(&self, sender_addr: String) -> StoreResult<bool> {
        self.exec(move |conn| ops::is_ooo_known_sender(conn, &sender_addr))
            .await
    }

    /// Evaluates recent inbox messages for an account read-only against RFC 3834 guardrails.
    pub async fn preview_ooo_for_account(
        &self,
        account_id: AccountId,
        config_override: Option<OutOfOfficeConfig>,
        now_ts: i64,
        limit: usize,
    ) -> StoreResult<OutOfOfficePreviewReport> {
        self.exec(move |conn| {
            ops::preview_ooo_for_account(conn, &account_id, config_override, now_ts, limit)
        })
        .await
    }
}
