//! Custom color labels domain model, preset palette, and validation helpers.

use serde::{Deserialize, Serialize};

/// Curated Atelier preset color tokens accepted for custom labels.
pub const LABEL_PRESET_COLORS: &[&str] = &[
    "indigo", "blue", "teal", "green", "amber", "orange", "pink", "purple", "red", "slate",
];

/// Maximum allowed Unicode scalar value (character) length for a label name.
pub const MAX_LABEL_NAME_CHARS: usize = 48;

/// A user-defined color-coded label that can be attached to messages.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MailLabel {
    pub id: String,
    pub name: String,
    pub color: String,
    #[serde(default)]
    pub position: i64,
    #[serde(default)]
    pub message_count: u64,
    #[serde(default)]
    pub created_at_ts: i64,
    #[serde(default)]
    pub updated_at_ts: i64,
}

/// Normalizes a raw color string by trimming and lowercasing it.
/// Returns the normalized preset name if it belongs to [`LABEL_PRESET_COLORS`],
/// otherwise falls back to `"indigo"`.
pub fn normalize_label_color(raw: &str) -> String {
    let lower = raw.trim().to_ascii_lowercase();
    if LABEL_PRESET_COLORS.contains(&lower.as_str()) {
        lower
    } else {
        "indigo".to_owned()
    }
}

/// Validates and trims a raw label name.
///
/// Rejects empty names, names containing control characters (`\r`, `\n`, `\0`, etc.),
/// and names longer than [`MAX_LABEL_NAME_CHARS`] Unicode characters.
pub fn validate_label_name(raw: &str) -> Result<String, String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return Err("label name cannot be empty".to_owned());
    }
    if trimmed.chars().any(char::is_control) {
        return Err("label name cannot contain control characters".to_owned());
    }
    if trimmed.chars().count() > MAX_LABEL_NAME_CHARS {
        return Err(format!(
            "label name must be at most {MAX_LABEL_NAME_CHARS} characters"
        ));
    }
    Ok(trimmed.to_owned())
}

/// Trims `id`, validates `name`, and normalizes `color` on a [`MailLabel`].
pub fn normalize_label(mut label: MailLabel) -> Result<MailLabel, String> {
    label.id = label.id.trim().to_owned();
    label.name = validate_label_name(&label.name)?;
    label.color = normalize_label_color(&label.color);
    Ok(label)
}

/// Prefix used for Plume-managed IMAP custom keywords.
const IMAP_KEYWORD_PREFIX: &str = "$plume_";
/// Sub-prefix indicating UTF-8 lowercase hex encoding for non-slug label names.
const IMAP_KEYWORD_HEX_SUBPREFIX: &str = "u_";
/// Maximum length of a plain ASCII slug encoded without hex escaping.
const MAX_PLAIN_IMAP_SLUG_LEN: usize = 32;

/// Returns `true` if `atom` is a non-empty RFC 3501 `atom` (`1*ATOM-CHAR`).
///
/// Rejects empty strings, control characters, whitespace, non-ASCII bytes, and
/// RFC 3501 atom-specials `(`, `)`, `{`, ` `, `%`, `*`, `"`, `\`, and `]`.
pub fn is_valid_imap_atom(atom: &str) -> bool {
    !atom.is_empty()
        && atom.bytes().all(|b| {
            (0x21..=0x7E).contains(&b)
                && !matches!(b, b'(' | b')' | b'{' | b'%' | b'*' | b'"' | b'\\' | b']')
        })
}

/// Encodes a Plume label name into a bijective, RFC 3501-safe IMAP keyword atom.
///
/// Pure lowercase ASCII slugs matching `[a-z0-9_-]{1,32}` that do not start with `"u_"`
/// encode directly as `$plume_<slug>`. All other valid label names (mixed-case, spaces,
/// Unicode, emoji, > 32 chars, or starting with `"u_"`) encode losslessly as
/// `$plume_u_<lowercase-hex-utf8>`.
pub fn encode_imap_keyword(label_name: &str) -> Result<String, String> {
    let validated = validate_label_name(label_name)?;
    let is_plain_slug = validated.len() <= MAX_PLAIN_IMAP_SLUG_LEN
        && !validated.starts_with(IMAP_KEYWORD_HEX_SUBPREFIX)
        && validated
            .bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'_' || b == b'-');

    if is_plain_slug {
        Ok(format!("{IMAP_KEYWORD_PREFIX}{validated}"))
    } else {
        let mut hex = String::with_capacity(validated.len() * 2);
        for b in validated.as_bytes() {
            use std::fmt::Write as _;
            let _ = write!(&mut hex, "{b:02x}");
        }
        Ok(format!(
            "{IMAP_KEYWORD_PREFIX}{IMAP_KEYWORD_HEX_SUBPREFIX}{hex}"
        ))
    }
}

/// Decodes a Plume IMAP keyword atom back into a validated label name.
///
/// Returns `None` if `atom` is not a valid RFC 3501 atom, does not have the `$plume_`
/// prefix (checked ASCII case-insensitively), contains malformed hex/UTF-8, or fails
/// [`validate_label_name`].
pub fn decode_imap_keyword(atom: &str) -> Option<String> {
    if !is_valid_imap_atom(atom) {
        return None;
    }
    let prefix_len = IMAP_KEYWORD_PREFIX.len();
    if atom.len() <= prefix_len || !atom[..prefix_len].eq_ignore_ascii_case(IMAP_KEYWORD_PREFIX) {
        return None;
    }
    let rest = &atom[prefix_len..];
    let sub_len = IMAP_KEYWORD_HEX_SUBPREFIX.len();
    if rest.len() >= sub_len && rest[..sub_len].eq_ignore_ascii_case(IMAP_KEYWORD_HEX_SUBPREFIX) {
        let hex = &rest[sub_len..];
        if hex.is_empty() || !hex.len().is_multiple_of(2) {
            return None;
        }
        let mut bytes = Vec::with_capacity(hex.len() / 2);
        let (pairs, _) = hex.as_bytes().as_chunks::<2>();
        for pair in pairs {
            let hi = decode_hex_nibble(pair[0])?;
            let lo = decode_hex_nibble(pair[1])?;
            bytes.push((hi << 4) | lo);
        }
        let decoded = String::from_utf8(bytes).ok()?;
        validate_label_name(&decoded).ok()
    } else {
        let lower = rest.to_ascii_lowercase();
        if !lower
            .bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'_' || b == b'-')
        {
            return None;
        }
        validate_label_name(&lower).ok()
    }
}

fn decode_hex_nibble(b: u8) -> Option<u8> {
    match b {
        b'0'..=b'9' => Some(b - b'0'),
        b'a'..=b'f' => Some(b - b'a' + 10),
        b'A'..=b'F' => Some(b - b'A' + 10),
        _ => None,
    }
}

/// Returns `true` if `label_id` is a Gmail system label (or `CATEGORY_*` label),
/// matched ASCII case-insensitively.
pub fn is_system_gmail_label(label_id: &str) -> bool {
    let upper = label_id.trim().to_ascii_uppercase();
    matches!(
        upper.as_str(),
        "INBOX"
            | "SENT"
            | "DRAFT"
            | "TRASH"
            | "SPAM"
            | "STARRED"
            | "UNREAD"
            | "IMPORTANT"
            | "CHAT"
            | "YELLOW_STAR"
    ) || upper.starts_with("CATEGORY_")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn normalize_label_color_accepts_all_presets_and_falls_back() {
        for &color in LABEL_PRESET_COLORS {
            assert_eq!(normalize_label_color(color), color);
            assert_eq!(
                normalize_label_color(&format!("  {}  ", color.to_uppercase())),
                color
            );
        }
        assert_eq!(normalize_label_color("neon-cyan"), "indigo");
        assert_eq!(normalize_label_color(""), "indigo");
        assert_eq!(normalize_label_color("   "), "indigo");
    }

    #[test]
    fn validate_label_name_enforces_rules_and_unicode_boundary() {
        assert_eq!(validate_label_name("  Q4 Launch  ").unwrap(), "Q4 Launch");
        assert_eq!(validate_label_name(" 财务报销 ").unwrap(), "财务报销");

        // Exact boundary (48 chars) passes, including CJK / emoji scalar values.
        let exact_48 = "标".repeat(MAX_LABEL_NAME_CHARS);
        assert_eq!(validate_label_name(&exact_48).unwrap(), exact_48);

        // 49 chars fails.
        let over_49 = "标".repeat(MAX_LABEL_NAME_CHARS + 1);
        assert!(validate_label_name(&over_49).is_err());

        // Empty / whitespace fails.
        assert!(validate_label_name("").is_err());
        assert!(validate_label_name("   \t  ").is_err());

        // Control characters fail.
        assert!(validate_label_name("Work\nUrgent").is_err());
        assert!(validate_label_name("Work\rUrgent").is_err());
        assert!(validate_label_name("Work\0Urgent").is_err());
        assert!(validate_label_name("Work\tUrgent").is_err());
    }

    #[test]
    fn normalize_label_trims_and_normalizes_fields() {
        let input = MailLabel {
            id: "  lbl-1  ".to_owned(),
            name: "  重要客户  ".to_owned(),
            color: "  TEAL ".to_owned(),
            position: 2,
            message_count: 5,
            created_at_ts: 100,
            updated_at_ts: 200,
        };
        let normalized = normalize_label(input).unwrap();
        assert_eq!(normalized.id, "lbl-1");
        assert_eq!(normalized.name, "重要客户");
        assert_eq!(normalized.color, "teal");
        assert_eq!(normalized.position, 2);
        assert_eq!(normalized.message_count, 5);

        let bad = MailLabel {
            id: String::new(),
            name: "   ".to_owned(),
            color: "unknown".to_owned(),
            position: 0,
            message_count: 0,
            created_at_ts: 0,
            updated_at_ts: 0,
        };
        assert!(normalize_label(bad).is_err());
    }

    #[test]
    fn imap_atom_validation_rejects_rfc3501_specials_and_controls() {
        assert!(is_valid_imap_atom("$plume_finance"));
        assert!(is_valid_imap_atom("$plume_u_e97175697065"));
        assert!(is_valid_imap_atom("simple-atom_123"));

        assert!(!is_valid_imap_atom(""));
        assert!(!is_valid_imap_atom("has space"));
        assert!(!is_valid_imap_atom("paren(open"));
        assert!(!is_valid_imap_atom("paren)close"));
        assert!(!is_valid_imap_atom("brace{open"));
        assert!(!is_valid_imap_atom("wild%card"));
        assert!(!is_valid_imap_atom("wild*card"));
        assert!(!is_valid_imap_atom("quote\"char"));
        assert!(!is_valid_imap_atom("back\\slash"));
        assert!(!is_valid_imap_atom("resp]bracket"));
        assert!(!is_valid_imap_atom("ctrl\r\n"));
        assert!(!is_valid_imap_atom("tab\tchar"));
        assert!(!is_valid_imap_atom("del\x7fchar"));
        assert!(!is_valid_imap_atom("重要项目"));
        assert!(!is_valid_imap_atom("Équipe"));
    }

    #[test]
    fn imap_keyword_codec_bijective_roundtrip_and_atom_safety() {
        // Plain lowercase ASCII slugs (<= 32 chars, not starting with u_)
        for plain in [
            "finance",
            "q4-launch",
            "vip_2026",
            "a",
            "0123456789abcdef0123456789abcdef",
        ] {
            let encoded = encode_imap_keyword(plain).unwrap();
            assert_eq!(encoded, format!("$plume_{plain}"));
            assert!(is_valid_imap_atom(&encoded));
            assert_eq!(decode_imap_keyword(&encoded).as_deref(), Some(plain));
            assert_eq!(
                decode_imap_keyword(&encoded.to_ascii_uppercase()).as_deref(),
                Some(plain)
            );
        }
        assert_eq!(
            decode_imap_keyword("$PLUME_FINANCE"),
            Some("finance".to_owned())
        );
        assert_eq!(decode_imap_keyword("$plume_bad!slug"), None);

        // Mixed-case, spaces, leading u_, > 32 chars, accented Unicode, CJK, emoji -> hex form
        let complex_cases = [
            "Finance",
            "Q4 Launch",
            "u_custom",
            "U_custom",
            "重要项目",
            "Équipe",
            "équipe",
            "Übersicht 2026",
            "🔥 Urgent!",
            "0123456789abcdef0123456789abcdef0", // 33 chars (> 32)
            "with(parens)*and\\slash",
        ];
        for name in complex_cases {
            let encoded = encode_imap_keyword(name).unwrap();
            assert!(
                encoded.starts_with("$plume_u_"),
                "expected hex encoding for '{name}', got '{encoded}'"
            );
            assert!(
                is_valid_imap_atom(&encoded),
                "must be valid atom: {encoded}"
            );
            assert_eq!(decode_imap_keyword(&encoded).as_deref(), Some(name));
            // Server uppercasing of hex keyword still decodes losslessly
            assert_eq!(
                decode_imap_keyword(&encoded.to_ascii_uppercase()).as_deref(),
                Some(name)
            );
        }

        // Trimming whitespace during encode
        assert_eq!(
            encode_imap_keyword("  finance  ").unwrap(),
            "$plume_finance"
        );

        // Invalid label names rejected by encoder
        assert!(encode_imap_keyword("").is_err());
        assert!(encode_imap_keyword("   ").is_err());
        assert!(encode_imap_keyword("bad\r\ninjection").is_err());

        // Hostile / invalid / non-Plume atoms rejected by decoder
        assert_eq!(decode_imap_keyword("$Forwarded"), None);
        assert_eq!(decode_imap_keyword("$plume_"), None);
        assert_eq!(decode_imap_keyword("$plume_u_"), None);
        assert_eq!(decode_imap_keyword("$plume_u_abc"), None); // odd hex length
        assert_eq!(decode_imap_keyword("$plume_u_zzzz"), None); // non-hex
        assert_eq!(decode_imap_keyword("$plume_u_ffff"), None); // invalid UTF-8
        assert_eq!(decode_imap_keyword("$plume_u_0d0a"), None); // control chars
        assert_eq!(decode_imap_keyword("$plume_bad atom"), None); // space (not atom)
        assert_eq!(decode_imap_keyword("$plume_bad)atom"), None); // atom-special
    }

    #[test]
    fn gmail_system_label_detection_is_case_insensitive() {
        for sys in [
            "INBOX",
            "inbox",
            "SENT",
            "DRAFT",
            "TRASH",
            "SPAM",
            "STARRED",
            "UNREAD",
            "IMPORTANT",
            "CHAT",
            "YELLOW_STAR",
            "CATEGORY_PERSONAL",
            "category_promotions",
            "Category_Updates",
            "  INBOX  ",
        ] {
            assert!(is_system_gmail_label(sys), "expected system label: {sys}");
        }

        for user_lbl in [
            "Label_1",
            "Finance",
            "重要项目",
            "Équipe",
            "CATEGORY",
            "my_inbox",
        ] {
            assert!(
                !is_system_gmail_label(user_lbl),
                "expected user label: {user_lbl}"
            );
        }
    }
}
