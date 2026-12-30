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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn normalize_label_color_accepts_all_presets_and_falls_back() {
        for &color in LABEL_PRESET_COLORS {
            assert_eq!(normalize_label_color(color), color);
            assert_eq!(normalize_label_color(&format!("  {}  ", color.to_uppercase())), color);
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
}
