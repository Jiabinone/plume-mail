#![forbid(unsafe_code)]

use plume_core::Result;
use serde::{Deserialize, Serialize};

use crate::AiClient;
use crate::parsers::strip_code_fences;
use crate::tasks::describe_language;

/// Single user-defined terminology constraint injected into streaming AI translation.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TranslationGlossaryItem {
    pub source: String,
    #[serde(default)]
    pub target: Option<String>,
    #[serde(default)]
    pub preserve_original: bool,
    #[serde(default)]
    pub note: Option<String>,
}

/// Final parsed subject and body produced by a streaming translation request.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TranslationStreamOutput {
    pub translated_subject: String,
    pub translated_body: String,
}

/// Final parsed subject, body, and accumulated reasoning trace produced by a streaming
/// translation request.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TranslationReasoningStreamOutput {
    pub translated_subject: String,
    pub translated_body: String,
    pub reasoning_trace: String,
}

const MAX_GLOSSARY_ITEMS: usize = 40;
const MAX_TRANSLATION_BODY_CHARS: usize = 12_000;

impl AiClient {
    /// Streams an email translation using the line-oriented `SUBJECT:` + `[SEG N]` protocol
    /// while also forwarding live model reasoning deltas to `on_reasoning`.
    ///
    /// Calls `complete_with_reasoning_stream` underneath so both OpenAI Responses API
    /// (`/responses`) and Chat Completions SSE endpoints stream incremental answer text and
    /// reasoning summary deltas simultaneously.
    #[allow(clippy::too_many_arguments)]
    pub async fn translate_stream_with_reasoning<FText, FReasoning>(
        &self,
        subject: &str,
        body: &str,
        target_language: &str,
        tone: &str,
        glossary: &[TranslationGlossaryItem],
        mut on_delta: FText,
        mut on_reasoning: FReasoning,
    ) -> Result<TranslationReasoningStreamOutput>
    where
        FText: FnMut(String) + Send,
        FReasoning: FnMut(String) + Send,
    {
        let (system, prompt) =
            build_translation_prompts(subject, body, target_language, tone, glossary);
        let out = self
            .complete_with_reasoning_stream(&system, &prompt, &mut on_delta, &mut on_reasoning)
            .await?;
        let parsed = parse_streaming_translation_output(&out.text, subject);
        Ok(TranslationReasoningStreamOutput {
            translated_subject: parsed.translated_subject,
            translated_body: parsed.translated_body,
            reasoning_trace: out.reasoning,
        })
    }

    /// Streams an email translation using the line-oriented `SUBJECT:` + `[SEG N]` protocol.
    ///
    /// Delegates to [`Self::translate_stream_with_reasoning`] while discarding reasoning deltas
    /// for backwards compatibility with callers that only consume translated text.
    pub async fn translate_stream<F>(
        &self,
        subject: &str,
        body: &str,
        target_language: &str,
        tone: &str,
        glossary: &[TranslationGlossaryItem],
        on_delta: F,
    ) -> Result<TranslationStreamOutput>
    where
        F: FnMut(String) + Send,
    {
        let out = self
            .translate_stream_with_reasoning(
                subject,
                body,
                target_language,
                tone,
                glossary,
                on_delta,
                |_| {},
            )
            .await?;
        Ok(TranslationStreamOutput {
            translated_subject: out.translated_subject,
            translated_body: out.translated_body,
        })
    }
}

fn build_translation_prompts(
    subject: &str,
    body: &str,
    target_language: &str,
    tone: &str,
    glossary: &[TranslationGlossaryItem],
) -> (String, String) {
    let has_subject = !subject.trim().is_empty();
    let has_seg_markers = body.contains("[SEG 0]") || body.contains("[SEG ");
    let lang_desc = describe_language(target_language);
    let tone_directive = describe_translation_tone(tone);
    let glossary_section = build_glossary_prompt_section(glossary);

    let format_rules = if has_seg_markers {
        if has_subject {
            "Output format (PLAIN TEXT ONLY — strictly NO JSON, NO markdown code fences, NO extra commentary):\n\
             Line 1 MUST be: SUBJECT: <translated subject>\n\
             Following lines MUST translate every `[SEG N]` line from the input, keeping each `[SEG N]` marker verbatim at the start of its own line with the exact same index number.\n\
             Never merge, split, drop, or reorder segments."
        } else {
            "Output format (PLAIN TEXT ONLY — strictly NO JSON, NO markdown code fences, NO extra commentary):\n\
             Translate every `[SEG N]` line from the input, keeping each `[SEG N]` marker verbatim at the start of its own line with the exact same index number.\n\
             Do not output a SUBJECT line. Never merge, split, drop, or reorder segments."
        }
    } else if has_subject {
        "Output format (PLAIN TEXT ONLY — strictly NO JSON, NO markdown code fences, NO extra commentary):\n\
         Line 1 MUST be: SUBJECT: <translated subject>\n\
         Followed by a blank line and the translated email body preserving paragraph breaks."
    } else {
        "Output format (PLAIN TEXT ONLY — strictly NO JSON, NO markdown code fences, NO extra commentary):\n\
         Output ONLY the translated email body preserving paragraph breaks."
    };

    let mut system = format!(
        "You are an expert bilingual email translator. Translate accurately into {lang_desc}.\n\
         Style & Tone: {tone_directive}\n\
         Preserve numbers, dates, URLs, email addresses, code identifiers, and line structure accurately.\n\
         {format_rules}"
    );
    if !glossary_section.is_empty() {
        system.push_str("\n\n");
        system.push_str(&glossary_section);
    }

    let truncated_body: String = body.chars().take(MAX_TRANSLATION_BODY_CHARS).collect();
    let prompt = if has_subject {
        format!(
            "Target language: {lang_desc}\nSubject: {}\n\nBody:\n{truncated_body}",
            subject.trim()
        )
    } else {
        format!("Target language: {lang_desc}\n\nBody:\n{truncated_body}")
    };

    (system, prompt)
}

pub(crate) fn describe_translation_tone(tone: &str) -> &'static str {
    match tone.trim().to_ascii_lowercase().as_str() {
        "formal" => {
            "Formal business register: polished, respectful, executive-ready phrasing suitable for clients and leadership."
        }
        "technical" => {
            "Technical & engineering register: precise domain terminology, clear structure, preserve API names, flags, metrics, and acronyms accurately."
        }
        "literal" => {
            "Faithful literal translation: stay closely aligned to the source wording and sentence structure with minimal paraphrasing."
        }
        _ => {
            "Natural & idiomatic: smooth, fluent, native-sounding phrasing that reads effortlessly while staying faithful to the original meaning."
        }
    }
}

pub(crate) fn build_glossary_prompt_section(glossary: &[TranslationGlossaryItem]) -> String {
    let mut lines: Vec<String> = Vec::new();
    for item in glossary {
        let source = item.source.trim();
        if source.is_empty() {
            continue;
        }
        let target = item
            .target
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty());
        let note = item
            .note
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty());

        let mut rule = if item.preserve_original || target.is_none() {
            format!("- \"{source}\" => KEEP ORIGINAL VERBATIM (do not translate; preserve exact casing)")
        } else if let Some(mapped) = target {
            format!("- \"{source}\" => MUST translate consistently as \"{mapped}\"")
        } else {
            continue;
        };
        if let Some(ctx) = note {
            rule.push_str(&format!(" [Context: {ctx}]"));
        }
        lines.push(rule);
        if lines.len() >= MAX_GLOSSARY_ITEMS {
            break;
        }
    }

    if lines.is_empty() {
        return String::new();
    }

    format!(
        "STRICT TERMINOLOGY GLOSSARY (you MUST follow every rule below without exception):\n{}",
        lines.join("\n")
    )
}

/// Parses a completed streaming translation payload (`SUBJECT: ...` + body / `[SEG N]` lines)
/// with graceful fallbacks when a model omits the `SUBJECT:` line or emits JSON.
pub fn parse_streaming_translation_output(
    raw: &str,
    fallback_subject: &str,
) -> TranslationStreamOutput {
    let cleaned = strip_code_fences(raw).trim();
    let fallback = fallback_subject.trim().to_owned();
    if cleaned.is_empty() {
        return TranslationStreamOutput {
            translated_subject: fallback,
            translated_body: String::new(),
        };
    }

    // Fallback if a model ignores plain-text instructions and returns JSON.
    if cleaned.starts_with('{') {
        #[derive(Deserialize)]
        struct JsonTransFallback {
            #[serde(default)]
            translated_subject: String,
            #[serde(default)]
            translated_body: String,
        }
        if let Ok(parsed) = serde_json::from_str::<JsonTransFallback>(cleaned)
            && (!parsed.translated_subject.trim().is_empty()
                || !parsed.translated_body.trim().is_empty())
        {
            let subj = parsed.translated_subject.trim();
            return TranslationStreamOutput {
                translated_subject: if subj.is_empty() {
                    fallback
                } else {
                    subj.to_owned()
                },
                translated_body: parsed.translated_body.trim().to_owned(),
            };
        }
    }

    let normalized = cleaned.replace("\r\n", "\n").replace('\r', "\n");
    let lines: Vec<&str> = normalized.lines().collect();

    if let Some((first_idx, first_line)) = lines
        .iter()
        .enumerate()
        .find(|(_, line)| !line.trim().is_empty())
        && let Some(subject_val) = extract_subject_header(first_line)
    {
        let mut body_start = first_idx + 1;
        while body_start < lines.len() {
            let trimmed = lines[body_start].trim();
            if trimmed.is_empty() || trimmed == "---" {
                body_start += 1;
            } else {
                break;
            }
        }
        let body = if body_start < lines.len() {
            lines[body_start..].join("\n").trim().to_owned()
        } else {
            String::new()
        };
        let resolved_subject = if subject_val.is_empty() {
            fallback
        } else {
            subject_val.to_owned()
        };
        return TranslationStreamOutput {
            translated_subject: resolved_subject,
            translated_body: body,
        };
    }

    TranslationStreamOutput {
        translated_subject: fallback,
        translated_body: normalized.trim().to_owned(),
    }
}

fn extract_subject_header(line: &str) -> Option<&str> {
    let trimmed = line.trim();
    if trimmed.len() >= 8 && trimmed[..8].eq_ignore_ascii_case("SUBJECT:") {
        return Some(trimmed[8..].trim());
    }
    if let Some(rest) = trimmed.strip_prefix("SUBJECT：") {
        return Some(rest.trim());
    }
    if let Some(rest) = trimmed.strip_prefix("主题:") {
        return Some(rest.trim());
    }
    if let Some(rest) = trimmed.strip_prefix("主题：") {
        return Some(rest.trim());
    }
    None
}
