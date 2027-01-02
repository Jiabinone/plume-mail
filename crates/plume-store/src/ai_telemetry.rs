#![forbid(unsafe_code)]

use crate::{
    Store, StoreResult,
    ops::{self, StoredAiTelemetryTrace},
};

impl Store {
    /// Persists an AI telemetry trace and prunes oldest rows beyond `max_rows`.
    pub async fn insert_ai_telemetry_trace(
        &self,
        trace: StoredAiTelemetryTrace,
        max_rows: usize,
    ) -> StoreResult<()> {
        self.exec(move |conn| ops::insert_ai_telemetry_trace(conn, &trace, max_rows))
            .await
    }

    /// Lists up to `limit` newest persisted AI telemetry traces.
    pub async fn list_ai_telemetry_traces(
        &self,
        limit: usize,
    ) -> StoreResult<Vec<StoredAiTelemetryTrace>> {
        self.exec(move |conn| ops::list_ai_telemetry_traces(conn, limit))
            .await
    }

    /// Deletes all persisted AI telemetry traces and returns the number of removed rows.
    pub async fn clear_ai_telemetry_traces(&self) -> StoreResult<usize> {
        self.exec(|conn| ops::clear_ai_telemetry_traces(conn)).await
    }
}
