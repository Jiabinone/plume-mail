//! Pure deterministic RFC 5545 iCalendar (`.ics`) parser and RSVP reply builder.

mod datetime;
mod parser;

#[cfg(test)]
mod tests;

use datetime::{current_utc_dtstamp, format_ics_datetime_prop};
use parser::{
    escape_ics_text, extract_calendar_blocks_for_parsing, normalize_and_cap_raw_ics,
    parse_vcalendar_lines, sanitize_ics_param_value, sanitize_ics_single_line, strip_mailto,
    unfold_ics_lines, validate_single_email,
};
use serde::{Deserialize, Serialize};

/// Maximum byte length retained for `CalendarInvite::raw_ics` (256 KiB).
pub(super) const MAX_RAW_ICS_BYTES: usize = 256 * 1024;
pub(super) const SECONDS_PER_DAY: i64 = 86_400;

/// Participant response status (`PARTSTAT`) for a calendar attendee.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum CalendarRsvpStatus {
    #[default]
    NeedsAction,
    Accepted,
    Tentative,
    Declined,
    Delegated,
    #[serde(other)]
    Unknown,
}

impl CalendarRsvpStatus {
    /// Parses an RFC 5545 `PARTSTAT` value (case-insensitive).
    pub fn from_ics_partstat(raw: &str) -> Self {
        match raw.trim().to_ascii_uppercase().as_str() {
            "NEEDS-ACTION" | "NEEDS_ACTION" => Self::NeedsAction,
            "ACCEPTED" => Self::Accepted,
            "TENTATIVE" => Self::Tentative,
            "DECLINED" => Self::Declined,
            "DELEGATED" => Self::Delegated,
            _ => Self::Unknown,
        }
    }

    /// Returns the canonical RFC 5545 `PARTSTAT` token.
    pub fn as_ics_partstat(self) -> &'static str {
        match self {
            Self::NeedsAction | Self::Unknown => "NEEDS-ACTION",
            Self::Accepted => "ACCEPTED",
            Self::Tentative => "TENTATIVE",
            Self::Declined => "DECLINED",
            Self::Delegated => "DELEGATED",
        }
    }
}

/// An invited participant in a calendar event.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CalendarAttendee {
    #[serde(default)]
    pub name: Option<String>,
    pub email: String,
    #[serde(default)]
    pub status: CalendarRsvpStatus,
    #[serde(default)]
    pub role: Option<String>,
}

/// Structured representation of a parsed RFC 5545 `VEVENT` invitation.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CalendarInvite {
    pub uid: String,
    pub summary: String,
    #[serde(default)]
    pub description: Option<String>,
    #[serde(default)]
    pub location: Option<String>,
    #[serde(default)]
    pub conference_url: Option<String>,
    #[serde(default)]
    pub organizer_name: Option<String>,
    #[serde(default)]
    pub organizer_email: Option<String>,
    #[serde(default)]
    pub attendees: Vec<CalendarAttendee>,
    pub start_raw: String,
    #[serde(default)]
    pub end_raw: Option<String>,
    #[serde(default)]
    pub start_ts: Option<i64>,
    #[serde(default)]
    pub end_ts: Option<i64>,
    #[serde(default)]
    pub timezone: Option<String>,
    #[serde(default)]
    pub is_all_day: bool,
    #[serde(default)]
    pub method: Option<String>,
    #[serde(default)]
    pub status: Option<String>,
    #[serde(default)]
    pub rrule: Option<String>,
    #[serde(default)]
    pub sequence: Option<u32>,
    #[serde(default)]
    pub raw_ics: String,
}

/// Extracts all `BEGIN:VCALENDAR` ... `END:VCALENDAR` blocks embedded in plain text
/// or email bodies (case-insensitive boundary markers).
pub fn extract_calendar_blocks_from_text(text: &str) -> Vec<String> {
    if text.is_empty() {
        return Vec::new();
    }

    // `to_ascii_lowercase` preserves UTF-8 byte offsets 1-to-1.
    let lower = text.to_ascii_lowercase();
    let begin_marker = "begin:vcalendar";
    let end_marker = "end:vcalendar";

    let mut blocks = Vec::new();
    let mut cursor = 0usize;

    while let Some(rel_start) = lower[cursor..].find(begin_marker) {
        let start = cursor + rel_start;
        let search_after = start + begin_marker.len();
        if let Some(rel_end) = lower[search_after..].find(end_marker) {
            let end = search_after + rel_end + end_marker.len();
            let raw_slice = &text[start..end];
            let normalized = normalize_and_cap_raw_ics(raw_slice);
            if !normalized.is_empty() {
                blocks.push(normalized);
            }
            cursor = end;
        } else {
            break;
        }
    }

    blocks
}

/// Parses one or more `VEVENT` entries from an RFC 5545 iCalendar payload.
///
/// Handles RFC 5545 line unfolding (`\r\n`/`\n` followed by space or tab),
/// case-insensitive property and parameter names, quoted parameters containing
/// commas or colons, `ESCAPED-CHAR` unescaping, nested `VALARM` isolation, and
/// malformed/truncated inputs without panicking.
pub fn parse_calendar_invites(raw_ics: &str) -> Vec<CalendarInvite> {
    let trimmed = raw_ics.trim_start_matches('\u{FEFF}').trim();
    if trimmed.is_empty() {
        return Vec::new();
    }

    let blocks = extract_calendar_blocks_for_parsing(trimmed);
    let mut invites = Vec::new();

    for block in blocks {
        let normalized_raw = normalize_and_cap_raw_ics(&block);
        let unfolded = unfold_ics_lines(&block);
        parse_vcalendar_lines(&unfolded, &normalized_raw, &mut invites);
    }

    invites
}

/// Builds a minimal valid RFC 5545 `METHOD:REPLY` calendar payload with CRLF line endings.
///
/// Strips raw CR, LF, and NUL control characters from injected single-line fields and
/// escapes special RFC 5545 text characters in `SUMMARY` and `COMMENT`.
pub fn build_rsvp_ics(
    invite: &CalendarInvite,
    attendee_email: &str,
    attendee_name: Option<&str>,
    response: CalendarRsvpStatus,
    comment: Option<&str>,
) -> String {
    let uid = sanitize_ics_single_line(&invite.uid);
    let uid = if uid.is_empty() {
        "plume-rsvp-event".to_owned()
    } else {
        uid
    };
    let summary = escape_ics_text(&invite.summary);
    let email = strip_mailto(&sanitize_ics_single_line(attendee_email));
    let partstat = response.as_ics_partstat();
    let dtstamp = current_utc_dtstamp();

    let mut lines = Vec::with_capacity(16);
    lines.push("BEGIN:VCALENDAR".to_owned());
    lines.push("VERSION:2.0".to_owned());
    lines.push("PRODID:-//Plume Mail//Calendar RSVP//EN".to_owned());
    lines.push("METHOD:REPLY".to_owned());
    lines.push("BEGIN:VEVENT".to_owned());
    lines.push(format!("UID:{uid}"));
    lines.push(format!("DTSTAMP:{dtstamp}"));

    let start_val = sanitize_ics_single_line(&invite.start_raw);
    if !start_val.is_empty() {
        lines.push(format_ics_datetime_prop(
            "DTSTART",
            &start_val,
            invite.is_all_day,
            invite.timezone.as_deref(),
        ));
    }

    if let Some(end_raw) = invite.end_raw.as_deref() {
        let end_val = sanitize_ics_single_line(end_raw);
        if !end_val.is_empty() {
            lines.push(format_ics_datetime_prop(
                "DTEND",
                &end_val,
                invite.is_all_day,
                invite.timezone.as_deref(),
            ));
        }
    }

    if !summary.is_empty() {
        lines.push(format!("SUMMARY:{summary}"));
    }

    if let Some(org_email_raw) = invite.organizer_email.as_deref()
        && let Some(org_email) = validate_single_email(org_email_raw)
    {
        if let Some(org_name) = invite
            .organizer_name
            .as_deref()
            .map(sanitize_ics_param_value)
            .filter(|s| !s.is_empty())
        {
            lines.push(format!("ORGANIZER;CN=\"{org_name}\":mailto:{org_email}"));
        } else {
            lines.push(format!("ORGANIZER:mailto:{org_email}"));
        }
    }

    if !email.is_empty() {
        if let Some(name) = attendee_name
            .map(sanitize_ics_param_value)
            .filter(|s| !s.is_empty())
        {
            lines.push(format!(
                "ATTENDEE;CN=\"{name}\";PARTSTAT={partstat}:mailto:{email}"
            ));
        } else {
            lines.push(format!("ATTENDEE;PARTSTAT={partstat}:mailto:{email}"));
        }
    }

    if let Some(seq) = invite.sequence {
        lines.push(format!("SEQUENCE:{seq}"));
    }

    if let Some(comment_raw) = comment {
        let escaped = escape_ics_text(comment_raw.trim());
        if !escaped.is_empty() {
            lines.push(format!("COMMENT:{escaped}"));
        }
    }

    lines.push("END:VEVENT".to_owned());
    lines.push("END:VCALENDAR".to_owned());

    let mut out = lines.join("\r\n");
    out.push_str("\r\n");
    out
}
