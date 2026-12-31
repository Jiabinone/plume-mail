mod html;
mod scoring;

#[cfg(test)]
mod tests;

use html::{extract_html_signals, normalize_text};
use scoring::{
    ACTION_EXPIRY_CUE_RE, CN_OTP_COMPOUND_RE, CandidateScore, DIRECT_OTP_KEYWORDS_RE,
    EN_OTP_COMPOUND_RE, EXPIRES_RE, EXPLICIT_LABEL_RE, MULTILINGUAL_OTP_RE, NEGATIVE_CONTEXT_RE,
    PLAUSIBLE_TOKEN_RE, REVERSE_LABEL_RE, collect_candidates_from_text, compute_intent_score,
    contains_bounded_code, has_strong_security_sender, infer_service_name, is_all_zeros,
    is_basic_plausible_code, length_prior, normalize_code,
};
use serde::{Deserialize, Serialize};
use std::collections::HashMap;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ExtractedOtp {
    pub code: String,
    pub service: Option<String>,
    pub expires_hint: Option<String>,
    pub confidence: f32,
}

#[derive(Debug, Clone, Copy)]
pub struct OtpExtractionInput<'a> {
    pub from_addr: &'a str,
    pub from_name: Option<&'a str>,
    pub subject: &'a str,
    pub text_body: &'a str,
    pub html_body: Option<&'a str>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct OtpExtractionOutcome {
    pub extracted: Option<ExtractedOtp>,
    /// Email-level authentication/verification intent score in `[0.0, 1.0]`.
    pub intent_score: f32,
    /// Highest candidate score observed in `[0.0, 1.0]` (even if below local accept threshold).
    pub best_candidate_score: f32,
    /// True when local extraction did not reach high-confidence acceptance, yet the email
    /// sits in the ambiguous gray zone and an optional async AI fallback is warranted.
    pub needs_ai_fallback: bool,
}

// ---------- Public API ----------

pub fn extract_verification_code(
    sender_display: &str,
    subject: &str,
    text_body: &str,
) -> Option<ExtractedOtp> {
    let (from_addr, from_name) = if sender_display.contains('@') {
        (sender_display, None)
    } else {
        ("", Some(sender_display))
    };
    extract_verification_code_rich(&OtpExtractionInput {
        from_addr,
        from_name,
        subject,
        text_body,
        html_body: None,
    })
    .extracted
}

pub fn has_security_otp_intent(
    subject: &str,
    text_body: &str,
    html_body: Option<&str>,
    from_addr: &str,
) -> bool {
    let norm_subject = normalize_text(subject);
    let norm_body = extract_plain_text_for_otp(text_body, html_body);
    let combined = format!("{norm_subject}\n{norm_body}");

    if CN_OTP_COMPOUND_RE.is_match(&combined)
        || EN_OTP_COMPOUND_RE.is_match(&combined)
        || DIRECT_OTP_KEYWORDS_RE.is_match(&combined)
        || MULTILINGUAL_OTP_RE.is_match(&combined)
    {
        // Exclude pure transactional/card-auth notifications that don't actually carry an explicit OTP label
        let has_explicit =
            EXPLICIT_LABEL_RE.is_match(&combined) || REVERSE_LABEL_RE.is_match(&combined);
        if NEGATIVE_CONTEXT_RE.is_match(&combined) && !has_explicit {
            return false;
        }
        return true;
    }

    let sender_strong = has_strong_security_sender(from_addr);
    sender_strong && ACTION_EXPIRY_CUE_RE.is_match(&combined)
}

pub fn extract_plain_text_for_otp(text_body: &str, html_body: Option<&str>) -> String {
    let norm_text = normalize_text(text_body);
    let html_plain = html_body.map(|h| extract_html_signals(h).plain_text);
    match html_plain {
        Some(hp) if !hp.trim().is_empty() => {
            if norm_text.trim().is_empty() {
                hp
            } else if norm_text.chars().count() < 320
                && hp.chars().count() > norm_text.chars().count() + 60
            {
                // Likely truncated preview (e.g., Graph body_preview) — prefer full HTML plain text
                hp
            } else {
                format!("{norm_text}\n{hp}")
            }
        }
        _ => norm_text,
    }
}

pub fn extract_verification_code_rich(input: &OtpExtractionInput<'_>) -> OtpExtractionOutcome {
    let norm_subject = normalize_text(input.subject);
    let norm_text = normalize_text(input.text_body);
    let html_signals = input.html_body.map(extract_html_signals);

    let mut body_sources: Vec<String> = Vec::new();
    if !norm_text.trim().is_empty() {
        body_sources.push(norm_text.clone());
    }
    if let Some(ref hs) = html_signals
        && !hs.plain_text.trim().is_empty()
        && hs.plain_text.trim() != norm_text.trim()
    {
        body_sources.push(hs.plain_text.clone());
    }
    let combined_body = body_sources.join("\n\n");
    let combined = format!("{norm_subject}\n{combined_body}");

    let has_explicit_anywhere =
        EXPLICIT_LABEL_RE.is_match(&combined) || REVERSE_LABEL_RE.is_match(&combined);
    let has_negative_context = NEGATIVE_CONTEXT_RE.is_match(&combined);

    let intent_score = compute_intent_score(
        &norm_subject,
        &combined_body,
        input.from_addr,
        has_explicit_anywhere,
        has_negative_context,
    );

    // Collect HTML visual prominence map (normalized code -> max bonus)
    let mut html_visual_bonuses: HashMap<String, (f32, bool)> = HashMap::new();
    if let Some(ref hs) = html_signals {
        for pc in &hs.prominent_codes {
            let entry = html_visual_bonuses
                .entry(pc.normalized_code.clone())
                .or_insert((0.0, false));
            if pc.visual_bonus > entry.0 {
                entry.0 = pc.visual_bonus;
            }
            entry.1 |= pc.is_split_cell;
        }
    }

    // Extract & score candidates across subject + body sources
    let mut best_scores: HashMap<String, CandidateScore> = HashMap::new();

    // Scan combined (subject + body)
    collect_candidates_from_text(
        &combined,
        norm_subject.len(),
        &html_visual_bonuses,
        &mut best_scores,
    );

    // Also inject any HTML prominent/split-cell codes directly in case plain text lacked context
    for (code, &(visual_bonus, is_split_cell)) in &html_visual_bonuses {
        if !is_basic_plausible_code(code) {
            continue;
        }
        let base = if is_split_cell { 0.50 } else { 0.36 };
        let len_bonus = length_prior(code);
        let score = (base + visual_bonus.min(0.32) + len_bonus).min(0.95);
        let entry = best_scores.entry(code.clone()).or_insert(CandidateScore {
            score: 0.0,
            explicit: false,
        });
        if score > entry.score {
            entry.score = score;
        }
    }

    // Choose globally best candidate
    let best = best_scores.into_iter().max_by(|a, b| {
        a.1.score
            .partial_cmp(&b.1.score)
            .unwrap_or(std::cmp::Ordering::Equal)
            .then_with(|| b.0.len().cmp(&a.0.len()))
    });

    let Some((best_code, best_info)) = best else {
        let has_plausible_token = PLAUSIBLE_TOKEN_RE.is_match(&combined)
            || input.html_body.is_some_and(|h| !h.trim().is_empty());
        let needs_ai_fallback =
            intent_score >= 0.32 && !has_negative_context && has_plausible_token;
        return OtpExtractionOutcome {
            extracted: None,
            intent_score,
            best_candidate_score: 0.0,
            needs_ai_fallback,
        };
    };

    let mut final_confidence = (0.45 * intent_score + 0.55 * best_info.score).clamp(0.0, 1.0);
    if best_info.explicit && intent_score >= 0.55 {
        final_confidence = (final_confidence + 0.08).min(0.98);
    }

    let vetoed_by_negative = has_negative_context && !best_info.explicit;
    let accept_locally = !vetoed_by_negative
        && final_confidence >= 0.72
        && (intent_score >= 0.30 || (best_info.score >= 0.78 && intent_score >= 0.15));

    if accept_locally {
        let sender_display = input
            .from_name
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .unwrap_or(input.from_addr);
        let service = infer_service_name(sender_display, input.from_addr, &norm_subject);
        let expires_hint = EXPIRES_RE
            .captures(&combined)
            .and_then(|c| c.get(1))
            .map(|m| m.as_str().trim().to_owned());

        return OtpExtractionOutcome {
            extracted: Some(ExtractedOtp {
                code: best_code,
                service,
                expires_hint,
                confidence: final_confidence,
            }),
            intent_score,
            best_candidate_score: best_info.score,
            needs_ai_fallback: false,
        };
    }

    let needs_ai_fallback = !vetoed_by_negative
        && ((intent_score >= 0.32 && best_info.score > 0.0)
            || (0.45..0.72).contains(&final_confidence));

    OtpExtractionOutcome {
        extracted: None,
        intent_score,
        best_candidate_score: best_info.score,
        needs_ai_fallback,
    }
}

/// Strict anti-hallucination validator for Layer 3 AI-extracted OTP codes.
/// Returns the normalized code ONLY if it is structurally valid AND genuinely appears
/// as a bounded token in the email's subject, plain text, or extracted HTML text.
pub fn validate_ai_extracted_otp(raw_code: &str, input: &OtpExtractionInput<'_>) -> Option<String> {
    let trimmed = normalize_text(raw_code);
    let stripped_prefix = trimmed
        .trim()
        .strip_prefix("G-")
        .or_else(|| trimmed.trim().strip_prefix("g-"))
        .unwrap_or(trimmed.trim());
    let normalized = normalize_code(stripped_prefix);

    if !is_basic_plausible_code(&normalized) {
        return None;
    }
    if is_all_zeros(&normalized) {
        return None;
    }
    if normalized.len() == 4
        && let Ok(num) = normalized.parse::<u32>()
        && (1990..=2039).contains(&num)
    {
        return None;
    }

    let norm_subject = normalize_text(input.subject);
    let norm_body = extract_plain_text_for_otp(input.text_body, input.html_body);
    let combined = format!("{norm_subject}\n{norm_body}");

    if contains_bounded_code(&combined, &normalized) {
        return Some(normalized);
    }

    // Also check split-cell reassembled HTML codes
    if let Some(html) = input.html_body {
        let signals = extract_html_signals(html);
        if signals
            .prominent_codes
            .iter()
            .any(|pc| pc.normalized_code.eq_ignore_ascii_case(&normalized))
        {
            return Some(normalized);
        }
    }

    None
}
