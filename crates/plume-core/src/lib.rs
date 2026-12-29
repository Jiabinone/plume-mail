pub mod error;
pub mod needs_reply;
pub mod otp;
pub mod presets;
pub mod proxy;
pub mod sanitize;
pub mod secret;
pub mod traits;
pub mod types;

pub use error::{CoreError, Result};
pub use needs_reply::{NeedsReplyInput, should_mark_needs_reply};
pub use otp::{ExtractedOtp, extract_verification_code};
pub use presets::{detect_preset_for_email, preset_by_id, provider_presets};
pub use proxy::{ProxyConfig, connect_tcp};
pub use sanitize::{SanitizedHtml, sanitize_email_html};
pub use secret::{SecretValue, Vault};
pub use traits::{FetchedMessage, MailBackend, MailSender, MessageFlagsUpdate, SyncDelta};
pub use types::*;
