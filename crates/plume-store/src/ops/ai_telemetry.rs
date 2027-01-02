#![forbid(unsafe_code)]

use crate::StoreResult;
use plume_core::AiScenario;
use rusqlite::{Connection, params};

pub const DEFAULT_MAX_AI_TELEMETRY_ROWS: usize = 200;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StoredAiTelemetryTrace {
    pub id: String,
    pub timestamp_ts: i64,
    pub scenario: AiScenario,
    pub model: String,
    pub protocol: String,
    pub sse_fallback: bool,
    pub reasoning_chunks: u64,
    pub latency_ms: u64,
    pub input_tokens: Option<u64>,
    pub output_tokens: Option<u64>,
    pub reasoning_tokens: Option<u64>,
    pub ok: bool,
    pub error_summary: Option<String>,
}

/// Parses a persisted scenario string into [`AiScenario`], falling back to `AiScenario::General`.
pub fn parse_ai_scenario(raw: &str) -> AiScenario {
    match raw.trim().to_ascii_lowercase().as_str() {
        "translation" => AiScenario::Translation,
        "analysis" => AiScenario::Analysis,
        "compose" => AiScenario::Compose,
        "triage" => AiScenario::Triage,
        _ => AiScenario::General,
    }
}

fn u64_to_sql_i64(value: u64) -> i64 {
    i64::try_from(value).unwrap_or(i64::MAX)
}

fn sql_i64_to_u64(value: i64) -> u64 {
    value.max(0) as u64
}

/// Persists a single AI telemetry trace (`INSERT OR REPLACE`) and prunes oldest rows beyond `max_rows`.
pub fn insert_ai_telemetry_trace(
    conn: &Connection,
    trace: &StoredAiTelemetryTrace,
    max_rows: usize,
) -> StoreResult<()> {
    let keep_rows = i64::try_from(max_rows.max(1)).unwrap_or(i64::MAX);
    conn.execute(
        "INSERT OR REPLACE INTO ai_telemetry_traces (
            id, timestamp_ts, scenario, model, protocol,
            sse_fallback, reasoning_chunks, latency_ms,
            input_tokens, output_tokens, reasoning_tokens,
            ok, error_summary
        ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13)",
        params![
            &trace.id,
            trace.timestamp_ts,
            trace.scenario.as_str(),
            &trace.model,
            &trace.protocol,
            i32::from(trace.sse_fallback),
            u64_to_sql_i64(trace.reasoning_chunks),
            u64_to_sql_i64(trace.latency_ms),
            trace.input_tokens.map(u64_to_sql_i64),
            trace.output_tokens.map(u64_to_sql_i64),
            trace.reasoning_tokens.map(u64_to_sql_i64),
            i32::from(trace.ok),
            trace.error_summary.as_deref(),
        ],
    )?;

    conn.execute(
        "DELETE FROM ai_telemetry_traces
         WHERE id NOT IN (
             SELECT id FROM ai_telemetry_traces
             ORDER BY timestamp_ts DESC, rowid DESC
             LIMIT ?1
         )",
        params![keep_rows],
    )?;

    Ok(())
}

/// Returns up to `limit` newest AI telemetry traces ordered by `timestamp_ts DESC, rowid DESC`.
pub fn list_ai_telemetry_traces(
    conn: &Connection,
    limit: usize,
) -> StoreResult<Vec<StoredAiTelemetryTrace>> {
    if limit == 0 {
        return Ok(Vec::new());
    }
    let sql_limit = i64::try_from(limit).unwrap_or(i64::MAX);
    let mut stmt = conn.prepare(
        "SELECT id, timestamp_ts, scenario, model, protocol,
                sse_fallback, reasoning_chunks, latency_ms,
                input_tokens, output_tokens, reasoning_tokens,
                ok, error_summary
         FROM ai_telemetry_traces
         ORDER BY timestamp_ts DESC, rowid DESC
         LIMIT ?1",
    )?;

    let rows = stmt.query_map(params![sql_limit], |r| {
        let scenario_raw: String = r.get(2)?;
        let input_tokens: Option<i64> = r.get(8)?;
        let output_tokens: Option<i64> = r.get(9)?;
        let reasoning_tokens: Option<i64> = r.get(10)?;
        Ok(StoredAiTelemetryTrace {
            id: r.get(0)?,
            timestamp_ts: r.get(1)?,
            scenario: parse_ai_scenario(&scenario_raw),
            model: r.get(3)?,
            protocol: r.get(4)?,
            sse_fallback: r.get::<_, i32>(5)? != 0,
            reasoning_chunks: sql_i64_to_u64(r.get::<_, i64>(6)?),
            latency_ms: sql_i64_to_u64(r.get::<_, i64>(7)?),
            input_tokens: input_tokens.map(sql_i64_to_u64),
            output_tokens: output_tokens.map(sql_i64_to_u64),
            reasoning_tokens: reasoning_tokens.map(sql_i64_to_u64),
            ok: r.get::<_, i32>(11)? != 0,
            error_summary: r.get(12)?,
        })
    })?;

    let mut out = Vec::new();
    for row in rows {
        out.push(row?);
    }
    Ok(out)
}

/// Deletes all persisted AI telemetry traces and returns the number of removed rows.
pub fn clear_ai_telemetry_traces(conn: &Connection) -> StoreResult<usize> {
    let deleted = conn.execute("DELETE FROM ai_telemetry_traces", [])?;
    Ok(deleted)
}
