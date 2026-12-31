#![forbid(unsafe_code)]

use plume_core::{AccountId, MessageId};
use serde::{Deserialize, Serialize};

pub use plume_core::{
    EvictMessageCacheResult, StorageHeavyMessage, StorageHeavySender, StorageSpaceHogsReport,
};

pub const STORAGE_SPACE_HOGS_DEFAULT_LIMIT: usize = 10;
pub const STORAGE_SPACE_HOGS_MAX_LIMIT: usize = 50;
pub const STORAGE_EVICT_CACHE_MAX_IDS: usize = 200;

/// Parameters for the `storage.space_hogs` JSON-RPC endpoint.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct StorageSpaceHogsParams {
    #[serde(default)]
    pub account_id: Option<AccountId>,
    #[serde(default)]
    pub limit: Option<usize>,
}

impl StorageSpaceHogsParams {
    pub fn effective_limit(&self) -> usize {
        self.limit
            .unwrap_or(STORAGE_SPACE_HOGS_DEFAULT_LIMIT)
            .clamp(1, STORAGE_SPACE_HOGS_MAX_LIMIT)
    }
}

/// Parameters for the `storage.evict_message_cache` JSON-RPC endpoint.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct StorageEvictCacheParams {
    #[serde(default)]
    pub message_ids: Vec<MessageId>,
}

impl StorageEvictCacheParams {
    pub fn validate(&self) -> Result<(), String> {
        if self.message_ids.is_empty() {
            return Err("message_ids must not be empty".to_owned());
        }
        if self.message_ids.len() > STORAGE_EVICT_CACHE_MAX_IDS {
            return Err(format!(
                "message_ids exceeds maximum batch size of {STORAGE_EVICT_CACHE_MAX_IDS}"
            ));
        }
        if self
            .message_ids
            .iter()
            .any(|id| id.as_str().trim().is_empty())
        {
            return Err("message_ids must not contain empty values".to_owned());
        }
        Ok(())
    }
}
