#![forbid(unsafe_code)]

use crate::{Store, StoreResult, ops};
use plume_core::{RecurringRunEntry, RecurringRunStatus, RecurringSchedule};

impl Store {
    pub async fn list_recurring_schedules(
        &self,
        account_id: Option<String>,
    ) -> StoreResult<Vec<RecurringSchedule>> {
        self.exec(move |conn| ops::list_recurring_schedules(conn, account_id.as_deref()))
            .await
    }

    pub async fn get_recurring_schedule(
        &self,
        schedule_id: String,
    ) -> StoreResult<Option<RecurringSchedule>> {
        self.exec(move |conn| ops::get_recurring_schedule(conn, &schedule_id))
            .await
    }

    pub async fn upsert_recurring_schedule(
        &self,
        schedule: RecurringSchedule,
        now_ts: i64,
    ) -> StoreResult<RecurringSchedule> {
        self.exec(move |conn| ops::upsert_recurring_schedule(conn, &schedule, now_ts))
            .await
    }

    pub async fn delete_recurring_schedule(&self, schedule_id: String) -> StoreResult<bool> {
        self.exec(move |conn| ops::delete_recurring_schedule(conn, &schedule_id))
            .await
    }

    pub async fn set_recurring_paused(
        &self,
        schedule_id: String,
        paused: bool,
        now_ts: i64,
    ) -> StoreResult<RecurringSchedule> {
        self.exec(move |conn| ops::set_recurring_paused(conn, &schedule_id, paused, now_ts))
            .await
    }

    pub async fn claim_due_recurring_schedules(
        &self,
        now_ts: i64,
        limit: usize,
    ) -> StoreResult<Vec<(RecurringSchedule, i64)>> {
        self.exec(move |conn| ops::claim_due_recurring_schedules(conn, now_ts, limit))
            .await
    }

    pub async fn record_recurring_run(
        &self,
        schedule_id: String,
        scheduled_for_ts: i64,
        outbox_id: Option<String>,
        status: RecurringRunStatus,
        created_at_ts: i64,
    ) -> StoreResult<RecurringRunEntry> {
        self.exec(move |conn| {
            ops::record_recurring_run(
                conn,
                &schedule_id,
                scheduled_for_ts,
                outbox_id.as_deref(),
                status,
                created_at_ts,
            )
        })
        .await
    }

    pub async fn list_recurring_runs(
        &self,
        schedule_id: String,
        limit: usize,
    ) -> StoreResult<Vec<RecurringRunEntry>> {
        self.exec(move |conn| ops::list_recurring_runs(conn, &schedule_id, limit))
            .await
    }

    pub async fn seed_recurring_schedule_exact(
        &self,
        schedule: RecurringSchedule,
    ) -> StoreResult<()> {
        self.exec(move |conn| ops::seed_recurring_schedule_exact(conn, &schedule))
            .await
    }
}
