//! Pure deterministic RFC 5545 iCalendar (`.ics`) parser and RSVP reply builder.

use regex::Regex;
use serde::{Deserialize, Serialize};
use std::sync::OnceLock;
use std::time::{SystemTime, UNIX_EPOCH};
use url::Url;

/// Maximum byte length retained for `CalendarInvite::raw_ics` (256 KiB).
const MAX_RAW_ICS_BYTES: usize = 256 * 1024;
const SECONDS_PER_DAY: i64 = 86_400;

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

// ---------------------------------------------------------------------------
// Internal parsing helpers
// ---------------------------------------------------------------------------

fn extract_calendar_blocks_for_parsing(input: &str) -> Vec<String> {
    let lower = input.to_ascii_lowercase();
    let begin_marker = "begin:vcalendar";
    let end_marker = "end:vcalendar";

    let mut blocks = Vec::new();
    let mut cursor = 0usize;

    while let Some(rel_start) = lower[cursor..].find(begin_marker) {
        let start = cursor + rel_start;
        let search_after = start + begin_marker.len();
        if let Some(rel_end) = lower[search_after..].find(end_marker) {
            let end = search_after + rel_end + end_marker.len();
            blocks.push(input[start..end].to_owned());
            cursor = end;
        } else {
            // Gracefully handle truncated VCALENDAR reaching EOF.
            blocks.push(input[start..].to_owned());
            break;
        }
    }

    blocks
}

fn normalize_and_cap_raw_ics(raw: &str) -> String {
    let trimmed = raw.trim_start_matches('\u{FEFF}').trim();
    if trimmed.len() > MAX_RAW_ICS_BYTES {
        return String::new();
    }

    let normalized = trimmed
        .replace("\r\n", "\n")
        .replace('\r', "\n")
        .replace('\n', "\r\n");

    if normalized.len() <= MAX_RAW_ICS_BYTES {
        normalized
    } else {
        String::new()
    }
}

fn unfold_ics_lines(raw: &str) -> Vec<String> {
    let normalized = raw
        .trim_start_matches('\u{FEFF}')
        .replace("\r\n", "\n")
        .replace('\r', "\n");

    let mut lines: Vec<String> = Vec::new();
    for line in normalized.split('\n') {
        if let Some(rest) = line.strip_prefix(' ').or_else(|| line.strip_prefix('\t')) {
            if let Some(last) = lines.last_mut() {
                last.push_str(rest);
            } else {
                lines.push(rest.to_owned());
            }
        } else if !line.is_empty() {
            lines.push(line.to_owned());
        }
    }
    lines
}

struct ContentLine {
    name: String,
    params: Vec<(String, String)>,
    value: String,
}

impl ContentLine {
    fn param(&self, key: &str) -> Option<&str> {
        self.params
            .iter()
            .find(|(k, _)| k.eq_ignore_ascii_case(key))
            .map(|(_, v)| v.as_str())
    }
}

fn parse_content_line(line: &str) -> Option<ContentLine> {
    let mut in_quotes = false;
    let mut colon_idx = None;

    for (idx, ch) in line.char_indices() {
        match ch {
            '"' => in_quotes = !in_quotes,
            ':' if !in_quotes => {
                colon_idx = Some(idx);
                break;
            }
            _ => {}
        }
    }

    let colon_idx = colon_idx?;
    let head = &line[..colon_idx];
    let value = line[colon_idx + 1..].to_owned();

    let segments = split_outside_quotes(head, ';');
    let name = segments.first()?.trim().to_ascii_uppercase();
    if name.is_empty() {
        return None;
    }

    let mut params = Vec::new();
    for seg in segments.iter().skip(1) {
        if let Some(eq_idx) = seg.find('=') {
            let p_name = seg[..eq_idx].trim().to_ascii_uppercase();
            let raw_val = seg[eq_idx + 1..].trim();
            let p_val = unquote_param(raw_val);
            if !p_name.is_empty() {
                params.push((p_name, p_val));
            }
        }
    }

    Some(ContentLine {
        name,
        params,
        value,
    })
}

fn split_outside_quotes(input: &str, sep: char) -> Vec<String> {
    let mut parts = Vec::new();
    let mut current = String::new();
    let mut in_quotes = false;

    for ch in input.chars() {
        match ch {
            '"' => {
                in_quotes = !in_quotes;
                current.push(ch);
            }
            c if c == sep && !in_quotes => {
                parts.push(std::mem::take(&mut current));
            }
            _ => current.push(ch),
        }
    }
    parts.push(current);
    parts
}

fn unquote_param(raw: &str) -> String {
    let trimmed = raw.trim();
    if trimmed.len() >= 2 && trimmed.starts_with('"') && trimmed.ends_with('"') {
        trimmed[1..trimmed.len() - 1].to_owned()
    } else {
        trimmed.to_owned()
    }
}

fn unescape_ics_text(raw: &str) -> String {
    let mut out = String::with_capacity(raw.len());
    let mut chars = raw.chars();
    while let Some(ch) = chars.next() {
        if ch == '\\' {
            match chars.next() {
                Some('n') | Some('N') => out.push('\n'),
                Some('\\') => out.push('\\'),
                Some(',') => out.push(','),
                Some(';') => out.push(';'),
                Some(other) => {
                    out.push('\\');
                    out.push(other);
                }
                None => out.push('\\'),
            }
        } else {
            out.push(ch);
        }
    }
    out
}

fn escape_ics_text(raw: &str) -> String {
    let mut out = String::with_capacity(raw.len());
    for ch in raw.chars() {
        match ch {
            '\0' | '\r' => {}
            '\n' => out.push_str("\\n"),
            '\\' => out.push_str("\\\\"),
            ';' => out.push_str("\\;"),
            ',' => out.push_str("\\,"),
            c if c.is_control() => {}
            c => out.push(c),
        }
    }
    out
}

fn sanitize_ics_single_line(raw: &str) -> String {
    raw.chars()
        .filter(|c| !matches!(c, '\r' | '\n' | '\0') && !c.is_control())
        .collect::<String>()
        .trim()
        .to_owned()
}

fn sanitize_ics_param_value(raw: &str) -> String {
    sanitize_ics_single_line(raw).replace('"', "'")
}

fn sanitize_ics_tzid(raw: &str) -> String {
    raw.chars()
        .filter(|c| !matches!(c, '"' | ';' | ':' | '\r' | '\n' | '\0') && !c.is_control())
        .collect::<String>()
        .trim()
        .to_owned()
}

fn strip_mailto(raw: &str) -> String {
    let trimmed = raw.trim();
    if trimmed.len() >= 7 && trimmed[..7].eq_ignore_ascii_case("mailto:") {
        trimmed[7..].trim().to_owned()
    } else {
        trimmed.to_owned()
    }
}

fn validate_single_email(raw: &str) -> Option<String> {
    let cleaned = strip_mailto(raw);
    if cleaned.is_empty() {
        return None;
    }
    if cleaned
        .chars()
        .any(|c| c.is_whitespace() || c.is_control() || matches!(c, ',' | ';' | '?' | '<' | '>'))
    {
        return None;
    }
    let (local, domain) = cleaned.split_once('@')?;
    if local.is_empty() || domain.is_empty() || domain.contains('@') {
        return None;
    }
    Some(cleaned)
}

#[derive(Default)]
struct VEventBuilder {
    uid: String,
    summary: String,
    description: Option<String>,
    location: Option<String>,
    explicit_conference_url: Option<String>,
    url_prop: Option<String>,
    organizer_name: Option<String>,
    organizer_email: Option<String>,
    attendees: Vec<CalendarAttendee>,
    start_raw: String,
    end_raw: Option<String>,
    start_tzid: Option<String>,
    end_tzid: Option<String>,
    start_is_date: bool,
    duration_secs: Option<i64>,
    status: Option<String>,
    rrule: Option<String>,
    sequence: Option<u32>,
}

impl VEventBuilder {
    fn build(
        self,
        calendar_method: Option<&str>,
        calendar_tz: Option<&str>,
        raw_ics: &str,
    ) -> Option<CalendarInvite> {
        let summary_trimmed = self.summary.trim().to_owned();
        let start_trimmed = self.start_raw.trim().to_owned();

        // Ignore events lacking both SUMMARY and DTSTART.
        if summary_trimmed.is_empty() && start_trimmed.is_empty() {
            return None;
        }

        let start_parsed = if start_trimmed.is_empty() {
            None
        } else {
            parse_ics_datetime(
                &start_trimmed,
                self.start_tzid.as_deref().or(calendar_tz),
                self.start_is_date,
            )
        };

        let is_all_day = self.start_is_date
            || start_parsed.as_ref().is_some_and(|p| p.is_all_day)
            || is_date_only_literal(&start_trimmed);

        let start_ts = start_parsed.as_ref().map(|p| p.epoch_secs);

        let end_parsed = self.end_raw.as_deref().and_then(|raw| {
            let trimmed = raw.trim();
            if trimmed.is_empty() {
                None
            } else {
                parse_ics_datetime(
                    trimmed,
                    self.end_tzid
                        .as_deref()
                        .or(self.start_tzid.as_deref())
                        .or(calendar_tz),
                    is_all_day,
                )
            }
        });

        let end_ts = end_parsed.as_ref().map(|p| p.epoch_secs).or_else(|| {
            match (start_ts, self.duration_secs) {
                (Some(s), Some(dur)) if dur > 0 => Some(s.saturating_add(dur)),
                _ => None,
            }
        });

        let timezone = self
            .start_tzid
            .or_else(|| {
                if start_trimmed.ends_with('Z') || start_trimmed.ends_with('z') {
                    Some("UTC".to_owned())
                } else {
                    calendar_tz.map(str::to_owned)
                }
            })
            .map(|tz| canonicalize_tzid(&tz))
            .filter(|s| !s.is_empty());

        let conference_url = resolve_conference_url(
            self.explicit_conference_url.as_deref(),
            self.url_prop.as_deref(),
            self.location.as_deref(),
            self.description.as_deref(),
        );

        Some(CalendarInvite {
            uid: self.uid.trim().to_owned(),
            summary: summary_trimmed,
            description: self.description.filter(|s| !s.trim().is_empty()),
            location: self.location.filter(|s| !s.trim().is_empty()),
            conference_url,
            organizer_name: self.organizer_name.filter(|s| !s.trim().is_empty()),
            organizer_email: self.organizer_email.filter(|s| !s.trim().is_empty()),
            attendees: self.attendees,
            start_raw: start_trimmed,
            end_raw: self.end_raw.filter(|s| !s.trim().is_empty()),
            start_ts,
            end_ts,
            timezone,
            is_all_day,
            method: calendar_method.map(str::to_owned),
            status: self.status.filter(|s| !s.trim().is_empty()),
            rrule: self.rrule.filter(|s| !s.trim().is_empty()),
            sequence: self.sequence,
            raw_ics: raw_ics.to_owned(),
        })
    }
}

fn parse_vcalendar_lines(lines: &[String], normalized_raw: &str, out: &mut Vec<CalendarInvite>) {
    let mut calendar_method: Option<String> = None;
    let mut calendar_tz: Option<String> = None;
    let mut component_stack: Vec<String> = Vec::new();
    let mut current_event: Option<VEventBuilder> = None;

    for raw_line in lines {
        let Some(prop) = parse_content_line(raw_line) else {
            continue;
        };

        if prop.name == "BEGIN" {
            let comp = prop.value.trim().to_ascii_uppercase();
            if comp == "VEVENT" && current_event.is_none() {
                current_event = Some(VEventBuilder::default());
            }
            component_stack.push(comp);
            continue;
        }

        if prop.name == "END" {
            let comp = prop.value.trim().to_ascii_uppercase();
            if comp == "VEVENT"
                && let Some(builder) = current_event.take()
                && let Some(invite) = builder.build(
                    calendar_method.as_deref(),
                    calendar_tz.as_deref(),
                    normalized_raw,
                )
            {
                out.push(invite);
            }
            if let Some(pos) = component_stack.iter().rposition(|c| c == &comp) {
                component_stack.truncate(pos);
            }
            continue;
        }

        let active_comp = component_stack.last().map(String::as_str);

        if active_comp == Some("VCALENDAR") || active_comp.is_none() {
            match prop.name.as_str() {
                "METHOD" => {
                    let m = prop.value.trim().to_ascii_uppercase();
                    if !m.is_empty() {
                        calendar_method = Some(m);
                    }
                }
                "X-WR-TIMEZONE" => {
                    let tz = prop.value.trim().to_owned();
                    if !tz.is_empty() {
                        calendar_tz = Some(tz);
                    }
                }
                _ => {}
            }
            continue;
        }

        // Only apply properties directly belonging to VEVENT (ignore nested VALARM, etc.).
        if active_comp != Some("VEVENT") {
            continue;
        }

        let Some(ev) = current_event.as_mut() else {
            continue;
        };

        match prop.name.as_str() {
            "UID" => ev.uid = prop.value.trim().to_owned(),
            "SUMMARY" => ev.summary = unescape_ics_text(prop.value.trim()),
            "DESCRIPTION" => {
                let text = unescape_ics_text(&prop.value);
                if !text.trim().is_empty() {
                    ev.description = Some(text);
                }
            }
            "LOCATION" => {
                let text = unescape_ics_text(prop.value.trim());
                if !text.trim().is_empty() {
                    ev.location = Some(text);
                }
            }
            "URL" => {
                let val = prop.value.trim().to_owned();
                if !val.is_empty() {
                    ev.url_prop = Some(val);
                }
            }
            "X-GOOGLE-CONFERENCE" | "X-MICROSOFT-SKYPETEAMSMEETINGURL" | "X-ZOOM-URL" => {
                if ev.explicit_conference_url.is_none() {
                    let val = prop.value.trim().to_owned();
                    if !val.is_empty() {
                        ev.explicit_conference_url = Some(val);
                    }
                }
            }
            "ORGANIZER" => {
                if let Some(email) = validate_single_email(&prop.value) {
                    ev.organizer_email = Some(email);
                }
                if let Some(cn) = prop.param("CN") {
                    let name = unescape_ics_text(cn.trim());
                    if !name.is_empty() {
                        ev.organizer_name = Some(name);
                    }
                }
            }
            "ATTENDEE" => {
                let email = strip_mailto(&prop.value);
                if !email.is_empty() {
                    let name = prop
                        .param("CN")
                        .map(|cn| unescape_ics_text(cn.trim()))
                        .filter(|s| !s.is_empty());
                    let status = prop
                        .param("PARTSTAT")
                        .map(CalendarRsvpStatus::from_ics_partstat)
                        .unwrap_or(CalendarRsvpStatus::NeedsAction);
                    let role = prop
                        .param("ROLE")
                        .map(|r| r.trim().to_ascii_uppercase())
                        .filter(|s| !s.is_empty());
                    ev.attendees.push(CalendarAttendee {
                        name,
                        email,
                        status,
                        role,
                    });
                }
            }
            "DTSTART" => {
                ev.start_raw = prop.value.trim().to_owned();
                if prop
                    .param("VALUE")
                    .is_some_and(|v| v.eq_ignore_ascii_case("DATE"))
                {
                    ev.start_is_date = true;
                }
                if let Some(tzid) = prop.param("TZID") {
                    let trimmed = tzid.trim();
                    if !trimmed.is_empty() {
                        ev.start_tzid = Some(trimmed.to_owned());
                    }
                }
            }
            "DTEND" => {
                let val = prop.value.trim().to_owned();
                if !val.is_empty() {
                    ev.end_raw = Some(val);
                }
                if let Some(tzid) = prop.param("TZID") {
                    let trimmed = tzid.trim();
                    if !trimmed.is_empty() {
                        ev.end_tzid = Some(trimmed.to_owned());
                    }
                }
            }
            "DURATION" => {
                ev.duration_secs = parse_ics_duration(prop.value.trim());
            }
            "STATUS" => {
                let val = prop.value.trim().to_ascii_uppercase();
                if !val.is_empty() {
                    ev.status = Some(val);
                }
            }
            "RRULE" => {
                let val = prop.value.trim().to_owned();
                if !val.is_empty() {
                    ev.rrule = Some(val);
                }
            }
            "SEQUENCE" => {
                ev.sequence = prop.value.trim().parse::<u32>().ok();
            }
            _ => {}
        }
    }

    // Flush a truncated VEVENT if EOF was reached before END:VEVENT.
    if let Some(builder) = current_event.take()
        && let Some(invite) = builder.build(
            calendar_method.as_deref(),
            calendar_tz.as_deref(),
            normalized_raw,
        )
    {
        out.push(invite);
    }
}

// ---------------------------------------------------------------------------
// Conference URL extraction & validation
// ---------------------------------------------------------------------------

fn validate_http_url(raw: &str) -> Option<String> {
    let cleaned = raw
        .trim()
        .trim_matches(['<', '>', '"', '\''])
        .trim_end_matches([')', ']', '}', '.', ',', ';', '!']);

    if cleaned.is_empty() {
        return None;
    }

    let parsed = Url::parse(cleaned).ok()?;
    let scheme = parsed.scheme();
    if !scheme.eq_ignore_ascii_case("https") && !scheme.eq_ignore_ascii_case("http") {
        return None;
    }
    if !parsed.username().is_empty() || parsed.password().is_some() {
        return None;
    }
    let host = parsed.host_str()?;
    if host.is_empty() {
        return None;
    }
    Some(parsed.as_str().to_owned())
}

fn conference_url_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| {
        Regex::new(
            r#"(?i)https?://(?:[a-z0-9-]+\.)?(?:zoom\.us|meet\.google\.com|teams\.microsoft\.com|teams\.live\.com|webex\.com|vc\.feishu\.cn|feishu\.cn|larksuite\.com|meeting\.dingtalk\.com|dingtalk\.com|meeting\.tencent\.com|voovmeeting\.com)/[^\s<>"'\)\]]+"#,
        )
        .expect("valid conference URL regex")
    })
}

fn extract_conference_link_from_text(text: &str) -> Option<String> {
    for mat in conference_url_regex().find_iter(text) {
        if let Some(valid) = validate_http_url(mat.as_str()) {
            return Some(valid);
        }
    }
    None
}

fn resolve_conference_url(
    explicit_conference_url: Option<&str>,
    url_prop: Option<&str>,
    location: Option<&str>,
    description: Option<&str>,
) -> Option<String> {
    if let Some(raw) = explicit_conference_url
        && let Some(valid) = validate_http_url(raw)
    {
        return Some(valid);
    }

    if let Some(raw) = url_prop
        && let Some(valid) = validate_http_url(raw)
    {
        return Some(valid);
    }

    if let Some(loc) = location {
        if let Some(valid) = extract_conference_link_from_text(loc) {
            return Some(valid);
        }
        // If the entire LOCATION field is an explicit http/https URL, accept it.
        if !loc.contains(char::is_whitespace)
            && let Some(valid) = validate_http_url(loc)
        {
            return Some(valid);
        }
    }

    if let Some(desc) = description
        && let Some(valid) = extract_conference_link_from_text(desc)
    {
        return Some(valid);
    }

    None
}

// ---------------------------------------------------------------------------
// Date/time & timezone parsing (pure stdlib)
// ---------------------------------------------------------------------------

struct ParsedDateTime {
    epoch_secs: i64,
    is_all_day: bool,
}

fn is_date_only_literal(raw: &str) -> bool {
    raw.len() == 8 && raw.bytes().all(|b| b.is_ascii_digit())
}

fn parse_ics_datetime(
    raw: &str,
    tzid: Option<&str>,
    force_date_only: bool,
) -> Option<ParsedDateTime> {
    let s = raw.trim();
    if s.len() < 8 {
        return None;
    }

    let year: i32 = s.get(0..4)?.parse().ok()?;
    let month: u32 = s.get(4..6)?.parse().ok()?;
    let day: u32 = s.get(6..8)?.parse().ok()?;

    if !(1..=12).contains(&month) || !(1..=31).contains(&day) {
        return None;
    }
    if day > days_in_month(year, month) {
        return None;
    }

    if force_date_only || s.len() == 8 {
        let days = days_from_civil(year, month, day);
        return Some(ParsedDateTime {
            epoch_secs: days * SECONDS_PER_DAY,
            is_all_day: true,
        });
    }

    let rest = s.get(8..)?;
    if !rest.starts_with('T') && !rest.starts_with('t') {
        return None;
    }

    let time_part = &rest[1..];
    let is_utc = time_part.ends_with('Z') || time_part.ends_with('z');
    let digits = if is_utc {
        &time_part[..time_part.len() - 1]
    } else {
        time_part
    };

    if digits.len() != 6 || !digits.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }

    let hour: u32 = digits[0..2].parse().ok()?;
    let minute: u32 = digits[2..4].parse().ok()?;
    let second: u32 = digits[4..6].parse().ok()?;

    if hour > 23 || minute > 59 || second > 60 {
        return None;
    }

    let days = days_from_civil(year, month, day);
    let naive_secs = days * SECONDS_PER_DAY
        + i64::from(hour) * 3600
        + i64::from(minute) * 60
        + i64::from(second.min(59));

    let offset_secs = if is_utc {
        0
    } else {
        // Floating local timestamp (no Z and no TZID) returns None; do not silently treat as UTC.
        let tz = tzid?;
        known_tz_offset_secs(tz, year, month, day)?
    };

    Some(ParsedDateTime {
        epoch_secs: naive_secs - offset_secs,
        is_all_day: false,
    })
}

fn canonicalize_tzid(raw: &str) -> String {
    let norm = raw.trim().trim_matches('"').trim();
    match norm.to_ascii_lowercase().as_str() {
        "pacific standard time" => "America/Los_Angeles".to_owned(),
        "mountain standard time" => "America/Denver".to_owned(),
        "central standard time" => "America/Chicago".to_owned(),
        "eastern standard time" => "America/New_York".to_owned(),
        "china standard time" => "Asia/Shanghai".to_owned(),
        "tokyo standard time" => "Asia/Tokyo".to_owned(),
        "gmt standard time" => "Europe/London".to_owned(),
        "w. europe standard time" => "Europe/Berlin".to_owned(),
        "romance standard time" => "Europe/Paris".to_owned(),
        "singapore standard time" => "Asia/Singapore".to_owned(),
        "india standard time" => "Asia/Kolkata".to_owned(),
        "korea standard time" => "Asia/Seoul".to_owned(),
        "aus eastern standard time" => "Australia/Sydney".to_owned(),
        "utc" => "UTC".to_owned(),
        _ => norm.to_owned(),
    }
}

fn known_tz_offset_secs(tzid: &str, year: i32, month: u32, day: u32) -> Option<i64> {
    let canonical = canonicalize_tzid(tzid);
    let lower = canonical.to_ascii_lowercase();

    match lower.as_str() {
        "utc" | "gmt" | "etc/utc" | "etc/gmt" | "z" => Some(0),
        "asia/shanghai" | "asia/chongqing" | "asia/hong_kong" | "asia/taipei"
        | "asia/singapore" | "cst" => Some(8 * 3600),
        "asia/tokyo" | "asia/seoul" | "jst" | "kst" => Some(9 * 3600),
        "asia/kolkata" | "asia/calcutta" | "ist" => Some(5 * 3600 + 1800),
        "asia/dubai" => Some(4 * 3600),
        "america/new_york" | "us/eastern" => Some(if is_us_dst(year, month, day) {
            -4 * 3600
        } else {
            -5 * 3600
        }),
        "america/chicago" | "us/central" => Some(if is_us_dst(year, month, day) {
            -5 * 3600
        } else {
            -6 * 3600
        }),
        "america/denver" | "us/mountain" => Some(if is_us_dst(year, month, day) {
            -6 * 3600
        } else {
            -7 * 3600
        }),
        "america/los_angeles" | "us/pacific" => Some(if is_us_dst(year, month, day) {
            -7 * 3600
        } else {
            -8 * 3600
        }),
        "europe/london" => Some(if is_eu_dst(year, month, day) { 3600 } else { 0 }),
        "europe/berlin"
        | "europe/paris"
        | "europe/amsterdam"
        | "europe/zurich"
        | "central europe standard time" => Some(if is_eu_dst(year, month, day) {
            2 * 3600
        } else {
            3600
        }),
        "australia/sydney" => au_sydney_offset_secs(year, month, day),
        _ => parse_fixed_utc_offset(&lower),
    }
}

fn au_sydney_offset_secs(year: i32, month: u32, day: u32) -> Option<i64> {
    match month {
        // AEST (UTC+10): May through September.
        5..=9 => Some(10 * 3600),
        // AEDT (UTC+11): November through March.
        11 | 12 | 1..=3 => Some(11 * 3600),
        // First Sunday in October: spring forward to AEDT. Return None on transition day.
        10 => {
            let oct_1_wd = weekday_sun0(year, 10, 1);
            let first_sun = 1 + ((7 - oct_1_wd) % 7);
            if day == first_sun {
                None
            } else if day > first_sun {
                Some(11 * 3600)
            } else {
                Some(10 * 3600)
            }
        }
        // First Sunday in April: fall back to AEST (ambiguous hour). Return None on transition day.
        4 => {
            let apr_1_wd = weekday_sun0(year, 4, 1);
            let first_sun = 1 + ((7 - apr_1_wd) % 7);
            if day == first_sun {
                None
            } else if day < first_sun {
                Some(11 * 3600)
            } else {
                Some(10 * 3600)
            }
        }
        _ => None,
    }
}

fn parse_fixed_utc_offset(lower: &str) -> Option<i64> {
    let rest = lower
        .strip_prefix("utc")
        .or_else(|| lower.strip_prefix("gmt"))?;
    let (sign, digits) = if let Some(d) = rest.strip_prefix('+') {
        (1i64, d)
    } else {
        let d = rest.strip_prefix('-')?;
        (-1i64, d)
    };

    let (hours_str, mins_str) = if let Some((h, m)) = digits.split_once(':') {
        (h, m)
    } else if digits.len() == 4 {
        (&digits[0..2], &digits[2..4])
    } else {
        (digits, "0")
    };

    let hours: i64 = hours_str.parse().ok()?;
    let mins: i64 = mins_str.parse().ok()?;
    if !(0..=14).contains(&hours) || !(0..=59).contains(&mins) {
        return None;
    }
    Some(sign * (hours * 3600 + mins * 60))
}

fn is_us_dst(year: i32, month: u32, day: u32) -> bool {
    if !(3..=11).contains(&month) {
        return false;
    }
    if (4..=10).contains(&month) {
        return true;
    }
    if month == 3 {
        // Second Sunday in March.
        let march_1_wd = weekday_sun0(year, 3, 1);
        let first_sun = 1 + ((7 - march_1_wd) % 7);
        let second_sun = first_sun + 7;
        day >= second_sun
    } else {
        // First Sunday in November.
        let nov_1_wd = weekday_sun0(year, 11, 1);
        let first_sun = 1 + ((7 - nov_1_wd) % 7);
        day < first_sun
    }
}

fn is_eu_dst(year: i32, month: u32, day: u32) -> bool {
    if !(3..=10).contains(&month) {
        return false;
    }
    if (4..=9).contains(&month) {
        return true;
    }
    if month == 3 {
        // Last Sunday in March.
        let march_31_wd = weekday_sun0(year, 3, 31);
        let last_sun = 31 - march_31_wd;
        day >= last_sun
    } else {
        // Last Sunday in October.
        let oct_31_wd = weekday_sun0(year, 10, 31);
        let last_sun = 31 - oct_31_wd;
        day < last_sun
    }
}

/// Day of week where 0 = Sunday, 1 = Monday, ..., 6 = Saturday.
fn weekday_sun0(year: i32, month: u32, day: u32) -> u32 {
    let days = days_from_civil(year, month, day);
    // 1970-01-01 was Thursday (4).
    (days + 4).rem_euclid(7) as u32
}

fn is_leap_year(year: i32) -> bool {
    (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)
}

fn days_in_month(year: i32, month: u32) -> u32 {
    match month {
        1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
        4 | 6 | 9 | 11 => 30,
        2 => {
            if is_leap_year(year) {
                29
            } else {
                28
            }
        }
        _ => 0,
    }
}

/// Howard Hinnant's civil-from-days inverse: days since 1970-01-01.
fn days_from_civil(year: i32, month: u32, day: u32) -> i64 {
    let y = i64::from(year) - if month <= 2 { 1 } else { 0 };
    let era = if y >= 0 { y } else { y - 399 } / 400;
    let yoe = (y - era * 400) as u64;
    let m = u64::from(month);
    let d = u64::from(day);
    let doy = (153 * (if m > 2 { m - 3 } else { m + 9 }) + 2) / 5 + d - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    era * 146_097 + (doe as i64) - 719_468
}

/// Converts Unix epoch seconds to `(year, month, day, hour, minute, second)` in UTC.
fn civil_from_epoch(epoch_secs: i64) -> (i32, u32, u32, u32, u32, u32) {
    let days = epoch_secs.div_euclid(SECONDS_PER_DAY);
    let rem = epoch_secs.rem_euclid(SECONDS_PER_DAY) as u32;
    let hour = rem / 3600;
    let minute = (rem % 3600) / 60;
    let second = rem % 60;

    let z = days + 719_468;
    let era = if z >= 0 { z } else { z - 146_096 } / 146_097;
    let doe = (z - era * 146_097) as u64;
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let y = (yoe as i64) + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = (doy - (153 * mp + 2) / 5 + 1) as u32;
    let m = (if mp < 10 { mp + 3 } else { mp - 9 }) as u32;
    let year = (y + if m <= 2 { 1 } else { 0 }) as i32;

    (year, m, d, hour, minute, second)
}

fn current_utc_dtstamp() -> String {
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or(0);
    let (y, m, d, hh, mm, ss) = civil_from_epoch(secs);
    format!("{y:04}{m:02}{d:02}T{hh:02}{mm:02}{ss:02}Z")
}

fn format_ics_datetime_prop(
    prop_name: &str,
    value: &str,
    is_all_day: bool,
    timezone: Option<&str>,
) -> String {
    if is_all_day && is_date_only_literal(value) {
        return format!("{prop_name};VALUE=DATE:{value}");
    }
    if !value.ends_with('Z')
        && !value.ends_with('z')
        && let Some(tz) = timezone
            .map(sanitize_ics_tzid)
            .filter(|s| !s.is_empty() && !s.eq_ignore_ascii_case("UTC"))
    {
        return format!("{prop_name};TZID=\"{tz}\":{value}");
    }
    format!("{prop_name}:{value}")
}

/// Parses a simple RFC 5545 positive duration such as `PT1H30M`, `PT45M`, `P1D`, `P1W`.
fn parse_ics_duration(raw: &str) -> Option<i64> {
    let s = raw.trim();
    let s = s.strip_prefix('+').unwrap_or(s);
    if s.starts_with('-') {
        return None;
    }
    let body = s.strip_prefix('P').or_else(|| s.strip_prefix('p'))?;
    if body.is_empty() {
        return None;
    }

    let mut total: i64 = 0;
    let mut num_buf = String::new();
    let mut in_time = false;

    for ch in body.chars() {
        if ch == 'T' || ch == 't' {
            in_time = true;
            continue;
        }
        if ch.is_ascii_digit() {
            num_buf.push(ch);
            continue;
        }
        let value: i64 = num_buf.parse().ok()?;
        num_buf.clear();
        let unit = match (in_time, ch.to_ascii_uppercase()) {
            (false, 'W') => 7 * SECONDS_PER_DAY,
            (false, 'D') => SECONDS_PER_DAY,
            (true, 'H') => 3600,
            (true, 'M') => 60,
            (true, 'S') => 1,
            _ => return None,
        };
        total = total.checked_add(value.checked_mul(unit)?)?;
    }

    (total > 0).then_some(total)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_unfolded_quoted_params_and_chinese_utf8() {
        let ics = concat!(
            "BEGIN:VCALENDAR\r\n",
            "VERSION:2.0\r\n",
            "METHOD:REQUEST\r\n",
            "BEGIN:VEVENT\r\n",
            "UID:evt-utf8-001@plume.local\r\n",
            "DTSTART;TZID=Asia/Shanghai:20260515T140000\r\n",
            "DTEND;TZID=Asia/Shanghai:20260515T153000\r\n",
            "SUMMARY:Q2 产品设计评审\r\n",
            " （Atelier 视觉定稿）\r\n",
            "LOCATION:上海总部 12F\\, 会议室 A\\; 线上同步\r\n",
            "DESCRIPTION:议程：\\n1. 评审初稿\\n2. 确认排期\\\\里程碑\r\n",
            "\t\\n会议链接：https://vc.feishu.cn/j/884129300\r\n",
            "ORGANIZER;CN=\"Lin, Zhiyao: Design\":mailto:lin@acme.dev\r\n",
            "ATTENDEE;CN=\"陈默\";PARTSTAT=ACCEPTED;ROLE=REQ-PARTICIPANT:mailto:chen@acme.dev\r\n",
            "ATTENDEE;CN=\"Alex, Wu\";PARTSTAT=TENTATIVE;ROLE=OPT-PARTICIPANT:MAILTO:alex@acme.dev\r\n",
            "STATUS:CONFIRMED\r\n",
            "SEQUENCE:2\r\n",
            "BEGIN:VALARM\r\n",
            "ACTION:DISPLAY\r\n",
            "SUMMARY:Reminder should not overwrite event summary\r\n",
            "DESCRIPTION:Alarm description should be ignored\r\n",
            "END:VALARM\r\n",
            "END:VEVENT\r\n",
            "END:VCALENDAR\r\n"
        );

        let invites = parse_calendar_invites(ics);
        assert_eq!(invites.len(), 1);
        let ev = &invites[0];
        assert_eq!(ev.uid, "evt-utf8-001@plume.local");
        assert_eq!(ev.summary, "Q2 产品设计评审（Atelier 视觉定稿）");
        assert_eq!(
            ev.location.as_deref(),
            Some("上海总部 12F, 会议室 A; 线上同步")
        );
        assert_eq!(
            ev.description.as_deref(),
            Some(
                "议程：\n1. 评审初稿\n2. 确认排期\\里程碑\n会议链接：https://vc.feishu.cn/j/884129300"
            )
        );
        assert_eq!(
            ev.conference_url.as_deref(),
            Some("https://vc.feishu.cn/j/884129300")
        );
        assert_eq!(ev.organizer_name.as_deref(), Some("Lin, Zhiyao: Design"));
        assert_eq!(ev.organizer_email.as_deref(), Some("lin@acme.dev"));
        assert_eq!(ev.attendees.len(), 2);
        assert_eq!(ev.attendees[0].name.as_deref(), Some("陈默"));
        assert_eq!(ev.attendees[0].email, "chen@acme.dev");
        assert_eq!(ev.attendees[0].status, CalendarRsvpStatus::Accepted);
        assert_eq!(ev.attendees[0].role.as_deref(), Some("REQ-PARTICIPANT"));
        assert_eq!(ev.attendees[1].name.as_deref(), Some("Alex, Wu"));
        assert_eq!(ev.attendees[1].email, "alex@acme.dev");
        assert_eq!(ev.attendees[1].status, CalendarRsvpStatus::Tentative);
        assert_eq!(ev.method.as_deref(), Some("REQUEST"));
        assert_eq!(ev.status.as_deref(), Some("CONFIRMED"));
        assert_eq!(ev.sequence, Some(2));
        assert_eq!(ev.timezone.as_deref(), Some("Asia/Shanghai"));
        assert!(!ev.is_all_day);

        // 2026-05-15 14:00:00 +08:00 == 2026-05-15 06:00:00 UTC
        let expected_start = days_from_civil(2026, 5, 15) * SECONDS_PER_DAY + 6 * 3600;
        let expected_end = expected_start + 5400;
        assert_eq!(ev.start_ts, Some(expected_start));
        assert_eq!(ev.end_ts, Some(expected_end));
        assert!(ev.raw_ics.contains("\r\n"));
    }

    #[test]
    fn parses_utc_z_all_day_and_rrule() {
        let ics = "\
BEGIN:VCALENDAR
VERSION:2.0
BEGIN:VEVENT
UID:utc-weekly@plume.local
DTSTART:20260601T090000Z
DTEND:20260601T100000Z
SUMMARY:Weekly Sync
RRULE:FREQ=WEEKLY;BYDAY=MO
END:VEVENT
BEGIN:VEVENT
UID:all-day-001@plume.local
DTSTART;VALUE=DATE:20260704
DTEND;VALUE=DATE:20260705
SUMMARY:Company Holiday
END:VEVENT
END:VCALENDAR";

        let invites = parse_calendar_invites(ics);
        assert_eq!(invites.len(), 2);

        let weekly = &invites[0];
        assert_eq!(weekly.timezone.as_deref(), Some("UTC"));
        assert!(!weekly.is_all_day);
        assert_eq!(weekly.rrule.as_deref(), Some("FREQ=WEEKLY;BYDAY=MO"));
        let expected_weekly = days_from_civil(2026, 6, 1) * SECONDS_PER_DAY + 9 * 3600;
        assert_eq!(weekly.start_ts, Some(expected_weekly));
        assert_eq!(weekly.end_ts, Some(expected_weekly + 3600));

        let holiday = &invites[1];
        assert!(holiday.is_all_day);
        assert_eq!(
            holiday.start_ts,
            Some(days_from_civil(2026, 7, 4) * SECONDS_PER_DAY)
        );
        assert_eq!(
            holiday.end_ts,
            Some(days_from_civil(2026, 7, 5) * SECONDS_PER_DAY)
        );
    }

    #[test]
    fn extracts_conference_url_and_rejects_unsafe_schemes() {
        let unsafe_ics = "\
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:unsafe-1
DTSTART:20260520T100000Z
SUMMARY:Malicious Link Test
URL:javascript:alert(1)
X-GOOGLE-CONFERENCE:data:text/html,<script>alert(1)</script>
LOCATION:javascript:void(0)
DESCRIPTION:Join safely at https://meet.google.com/abc-defg-hij).
END:VEVENT
END:VCALENDAR";

        let invites = parse_calendar_invites(unsafe_ics);
        assert_eq!(invites.len(), 1);
        assert_eq!(
            invites[0].conference_url.as_deref(),
            Some("https://meet.google.com/abc-defg-hij")
        );

        let only_unsafe = "\
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:unsafe-2
DTSTART:20260520T100000Z
SUMMARY:No Safe Link
URL:javascript:alert(1)
LOCATION:data:text/plain;base64,SGVsbG8=
END:VEVENT
END:VCALENDAR";

        let invites2 = parse_calendar_invites(only_unsafe);
        assert_eq!(invites2.len(), 1);
        assert_eq!(invites2[0].conference_url, None);
    }

    #[test]
    fn handles_malformed_truncated_and_empty_events_gracefully() {
        assert!(parse_calendar_invites("").is_empty());
        assert!(parse_calendar_invites("not a calendar at all").is_empty());

        let empty_event = "\
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:empty-event
DESCRIPTION:No summary and no dtstart
END:VEVENT
END:VCALENDAR";
        assert!(parse_calendar_invites(empty_event).is_empty());

        let truncated = "\
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:trunc-1
DTSTART:20260801T120000Z
SUMMARY:Truncated Event Without End";
        let parsed = parse_calendar_invites(truncated);
        assert_eq!(parsed.len(), 1);
        assert_eq!(parsed[0].uid, "trunc-1");
        assert_eq!(parsed[0].summary, "Truncated Event Without End");
    }

    #[test]
    fn extracts_embedded_calendar_blocks_from_plain_text() {
        let email_body = "\
Hi team, forwarding the invite below:\n\
\n\
begin:vcalendar\n\
VERSION:2.0\n\
BEGIN:VEVENT\n\
UID:inline-1\n\
DTSTART:20260901T080000Z\n\
SUMMARY:Inline Forwarded Invite\n\
END:VEVENT\n\
End:VCalendar\n\
\n\
Thanks!";

        let blocks = extract_calendar_blocks_from_text(email_body);
        assert_eq!(blocks.len(), 1);
        assert!(blocks[0].starts_with("begin:vcalendar\r\n"));
        assert!(blocks[0].ends_with("End:VCalendar"));

        let invites = parse_calendar_invites(&blocks[0]);
        assert_eq!(invites.len(), 1);
        assert_eq!(invites[0].summary, "Inline Forwarded Invite");
    }

    #[test]
    fn builds_rsvp_ics_with_crlf_and_injection_escaping() {
        let invite = CalendarInvite {
            uid: "uid-123\r\nINJECTED:bad".to_owned(),
            summary: "Design Review, Q2; Draft\nLine 2".to_owned(),
            description: None,
            location: None,
            conference_url: None,
            organizer_name: Some("Lin \"Zhiyao\"\r\nEvil".to_owned()),
            organizer_email: Some("mailto:lin@acme.dev\r\nBCC:x@y.z".to_owned()),
            attendees: vec![],
            start_raw: "20260515T140000".to_owned(),
            end_raw: Some("20260515T150000".to_owned()),
            start_ts: None,
            end_ts: None,
            timezone: Some("Asia/Shanghai".to_owned()),
            is_all_day: false,
            method: Some("REQUEST".to_owned()),
            status: Some("CONFIRMED".to_owned()),
            rrule: None,
            sequence: Some(1),
            raw_ics: String::new(),
        };

        let reply = build_rsvp_ics(
            &invite,
            "me@acme.dev\r\nX-EVIL:1",
            Some("Jiabin \"Feng\"\nTest"),
            CalendarRsvpStatus::Accepted,
            Some("Sounds good, see you there; thanks!\nBest"),
        );

        assert!(reply.ends_with("\r\n"));
        assert!(!reply.contains("\r\nINJECTED:bad"));
        assert!(!reply.contains("\r\nX-EVIL:1"));
        assert!(reply.contains("METHOD:REPLY\r\n"));
        assert!(reply.contains("UID:uid-123INJECTED:bad\r\n"));
        assert!(reply.contains("SUMMARY:Design Review\\, Q2\\; Draft\\nLine 2\r\n"));
        assert!(reply.contains("DTSTART;TZID=\"Asia/Shanghai\":20260515T140000\r\n"));
        assert!(reply.contains(
            "ATTENDEE;CN=\"Jiabin 'Feng'Test\";PARTSTAT=ACCEPTED:mailto:me@acme.devX-EVIL:1\r\n"
        ));
        assert!(reply.contains("COMMENT:Sounds good\\, see you there\\; thanks!\\nBest\r\n"));

        // Verify every line separator is strictly CRLF (no bare LF).
        let stripped = reply.replace("\r\n", "");
        assert!(!stripped.contains('\n'));
        assert!(!stripped.contains('\r'));
    }

    #[test]
    fn rejects_credentialed_phishing_conference_urls() {
        assert_eq!(
            validate_http_url("https://zoom.us@evil-phish.example/j/123"),
            None
        );
        assert_eq!(validate_http_url("https://user:pass@zoom.us/j/123"), None);
        assert_eq!(validate_http_url("https://:pass@zoom.us/j/123"), None);

        let phish_ics = "\
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:phish-1
DTSTART:20260520T100000Z
SUMMARY:Phishing Meeting
URL:https://zoom.us@evil-phish.example/j/123
X-ZOOM-URL:https://zoom.us@evil-phish.example/j/123
LOCATION:https://zoom.us@evil-phish.example/j/123
DESCRIPTION:Join https://zoom.us@evil-phish.example/j/123
END:VEVENT
END:VCALENDAR";

        let invites = parse_calendar_invites(phish_ics);
        assert_eq!(invites.len(), 1);
        assert_eq!(invites[0].conference_url, None);
    }

    #[test]
    fn canonicalizes_windows_tzid_and_avoids_utc_fallback_for_unknown_or_floating() {
        let ics = "\
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:win-tz-1
DTSTART;TZID=\"Pacific Standard Time\":20260515T090000
DTEND;TZID=\"Pacific Standard Time\":20260515T100000
SUMMARY:Pacific Sync
END:VEVENT
BEGIN:VEVENT
UID:unknown-tz-1
DTSTART;TZID=America/Toronto:20260515T090000
DTEND;TZID=America/Toronto:20260515T100000
SUMMARY:Toronto Sync
END:VEVENT
BEGIN:VEVENT
UID:floating-1
DTSTART:20260515T090000
DTEND:20260515T100000
SUMMARY:Floating Sync
END:VEVENT
BEGIN:VEVENT
UID:sydney-dst-1
DTSTART;TZID=\"AUS Eastern Standard Time\":20260115T090000
SUMMARY:Sydney Summer
END:VEVENT
BEGIN:VEVENT
UID:sydney-ambig-1
DTSTART;TZID=Australia/Sydney:20260405T023000
SUMMARY:Sydney DST Transition
END:VEVENT
END:VCALENDAR";

        let invites = parse_calendar_invites(ics);
        assert_eq!(invites.len(), 5);

        // Windows TZID canonicalized to IANA and offset computed (PDT = UTC-7 in May).
        assert_eq!(invites[0].timezone.as_deref(), Some("America/Los_Angeles"));
        let expected_pdt = days_from_civil(2026, 5, 15) * SECONDS_PER_DAY + 16 * 3600;
        assert_eq!(invites[0].start_ts, Some(expected_pdt));
        assert_eq!(invites[0].end_ts, Some(expected_pdt + 3600));

        // Unrecognized IANA TZID returns None for start_ts/end_ts while preserving raw & timezone.
        assert_eq!(invites[1].timezone.as_deref(), Some("America/Toronto"));
        assert_eq!(invites[1].start_raw, "20260515T090000");
        assert_eq!(invites[1].start_ts, None);
        assert_eq!(invites[1].end_ts, None);

        // Floating timestamp returns None for start_ts/end_ts while preserving start_raw.
        assert_eq!(invites[2].timezone, None);
        assert_eq!(invites[2].start_raw, "20260515T090000");
        assert_eq!(invites[2].start_ts, None);
        assert_eq!(invites[2].end_ts, None);

        // Australia/Sydney summer (Jan) uses AEDT (+11) and canonicalizes Windows TZID.
        assert_eq!(invites[3].timezone.as_deref(), Some("Australia/Sydney"));
        let expected_aedt = days_from_civil(2026, 1, 15) * SECONDS_PER_DAY - 2 * 3600;
        assert_eq!(invites[3].start_ts, Some(expected_aedt));

        // Australia/Sydney transition day (first Sunday in April 2026 = Apr 5) returns None.
        assert_eq!(invites[4].timezone.as_deref(), Some("Australia/Sydney"));
        assert_eq!(invites[4].start_ts, None);
    }

    #[test]
    fn validates_organizer_email_and_prevents_tzid_parameter_injection() {
        let multi_org_ics = "\
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:org-multi
DTSTART:20260520T100000Z
SUMMARY:Multi Organizer Injection
ORGANIZER:mailto:org@a.com, extra@b.com
END:VEVENT
END:VCALENDAR";

        let invites = parse_calendar_invites(multi_org_ics);
        assert_eq!(invites.len(), 1);
        assert_eq!(invites[0].organizer_email, None);

        // Injected TZID must be quoted and stripped of ", ;, :, CR, LF, NUL.
        let mut injected = invites[0].clone();
        injected.start_raw = "20260520T100000".to_owned();
        injected.timezone = Some("Asia/Shanghai\";VALUE=TEXT:evil\r\nX-BAD:1\0".to_owned());
        let reply = build_rsvp_ics(
            &injected,
            "me@acme.dev",
            None,
            CalendarRsvpStatus::Tentative,
            None,
        );
        assert!(
            reply
                .contains("DTSTART;TZID=\"Asia/ShanghaiVALUE=TEXTevilX-BAD1\":20260520T100000\r\n")
        );
        assert!(!reply.contains("\r\nX-BAD:1"));
    }

    #[test]
    fn oversized_raw_ics_is_not_truncated_mid_vevent() {
        let padding = "A".repeat(MAX_RAW_ICS_BYTES + 1024);
        let huge_ics = format!(
            "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:huge-1\r\nDTSTART:20260520T100000Z\r\nSUMMARY:Huge Event\r\nDESCRIPTION:{padding}\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
        );
        let invites = parse_calendar_invites(&huge_ics);
        assert_eq!(invites.len(), 1);
        assert_eq!(invites[0].summary, "Huge Event");
        assert!(invites[0].raw_ics.is_empty());
    }
}
