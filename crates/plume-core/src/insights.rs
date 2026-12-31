#![forbid(unsafe_code)]

use crate::AccountId;
use serde::{Deserialize, Serialize};

/// Default rolling time window in days for inbox insights.
pub const DEFAULT_INSIGHTS_WINDOW_DAYS: u32 = 30;

/// Maximum number of top senders included in an insights report.
pub const INSIGHTS_TOP_SENDERS_LIMIT: usize = 8;

/// Supported rolling time windows for local inbox insights.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub enum InboxInsightsWindow {
    Days7 = 7,
    Days30 = 30,
    Days90 = 90,
}

impl InboxInsightsWindow {
    pub const fn days(self) -> u32 {
        self as u32
    }

    pub const fn from_days(days: u32) -> Self {
        match days {
            0 => Self::Days30,
            1..=14 => Self::Days7,
            15..=60 => Self::Days30,
            _ => Self::Days90,
        }
    }
}

/// Clamps an arbitrary requested day count to the supported `{7, 30, 90}` windows.
/// A value of `0` defaults to `30`.
pub const fn clamp_insights_days(days: u32) -> u32 {
    InboxInsightsWindow::from_days(days).days()
}

/// High-level KPI metrics for the selected time window.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct InboxInsightsOverview {
    pub window_days: u32,
    pub total_received: u64,
    pub unread_count: u64,
    pub starred_count: u64,
    pub needs_reply_count: u64,
    pub read_rate_pct: f64,
    pub avg_per_day: f64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub peak_hour_utc: Option<u8>,
}

/// Daily arrival and unread count point for a single UTC calendar day (`YYYY-MM-DD`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DailyVolumePoint {
    pub day_key: String,
    pub received: u64,
    pub unread: u64,
}

/// Message volume and share percentage for a single mail category.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct CategoryBreakdownItem {
    pub category: String,
    pub count: u64,
    pub share_pct: f64,
}

/// Hourly arrival count for a UTC hour (`0..=23`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HourlyBucket {
    pub hour: u8,
    pub count: u64,
}

/// Ranked sender activity and read-rate summary.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TopSenderInsight {
    pub sender_addr: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub sender_name: Option<String>,
    pub total_count: u64,
    pub unread_count: u64,
    pub read_rate_pct: f64,
}

/// Complete local inbox activity and triage insights report.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct InboxInsightsReport {
    pub generated_at_ts: i64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub account_id: Option<AccountId>,
    pub overview: InboxInsightsOverview,
    pub daily_volume: Vec<DailyVolumePoint>,
    pub categories: Vec<CategoryBreakdownItem>,
    pub hourly_distribution: Vec<HourlyBucket>,
    pub top_senders: Vec<TopSenderInsight>,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn clamp_insights_days_maps_to_supported_windows() {
        assert_eq!(clamp_insights_days(0), 30);
        assert_eq!(clamp_insights_days(1), 7);
        assert_eq!(clamp_insights_days(7), 7);
        assert_eq!(clamp_insights_days(14), 7);
        assert_eq!(clamp_insights_days(15), 30);
        assert_eq!(clamp_insights_days(30), 30);
        assert_eq!(clamp_insights_days(60), 30);
        assert_eq!(clamp_insights_days(61), 90);
        assert_eq!(clamp_insights_days(90), 90);
        assert_eq!(clamp_insights_days(365), 90);
    }
}
