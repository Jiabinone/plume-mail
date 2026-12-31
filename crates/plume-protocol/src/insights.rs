#![forbid(unsafe_code)]

use plume_core::AccountId;
use serde::{Deserialize, Serialize};

pub use plume_core::{
    CategoryBreakdownItem, DailyVolumePoint, HourlyBucket, InboxInsightsOverview,
    InboxInsightsReport, InboxInsightsWindow, TopSenderInsight,
};

/// Parameters for the `inbox.insights` JSON-RPC endpoint.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct InboxInsightsParams {
    #[serde(default)]
    pub window_days: Option<u32>,
    #[serde(default)]
    pub account_id: Option<AccountId>,
}
