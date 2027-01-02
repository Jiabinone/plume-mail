#![forbid(unsafe_code)]

use plume_core::Result;

use crate::AiClient;
use crate::parsers::strip_code_fences;
use crate::streaming_reasoning::StreamedReasoningOutput;
use crate::translation::{TranslationGlossaryItem, build_glossary_prompt_section};

const MAX_COMPLETE_STREAM_PROMPT_CHARS: usize = 16_000;

impl AiClient {
    /// Streams a generic text or structured-JSON completion along with live model
    /// reasoning/thinking deltas via [`Self::complete_with_reasoning_stream`].
    ///
    /// Uses the same system prompt assembly semantics as [`Self::complete_text`]
    /// (custom system fallback, optional JSON mode constraint, `output_language`
    /// prose directive, and optional terminology glossary rules), while preserving
    /// Responses API `/responses` SSE, Chat Completions fallback, CLI fallback,
    /// scenario routing, and telemetry.
    #[allow(clippy::too_many_arguments)]
    pub async fn complete_text_stream_with_reasoning(
        &self,
        system: Option<&str>,
        prompt: &str,
        output_language: Option<&str>,
        response_format: Option<&str>,
        glossary: &[TranslationGlossaryItem],
        on_text: &mut (dyn FnMut(String) + Send),
        on_reasoning: &mut (dyn FnMut(String) + Send),
    ) -> Result<StreamedReasoningOutput> {
        let wants_json = response_format
            .and_then(trim_non_empty)
            .is_some_and(|fmt| fmt.eq_ignore_ascii_case("json"));
        let system_prompt =
            build_complete_stream_system_prompt(system, output_language, wants_json, glossary);
        let truncated_prompt: String = prompt
            .chars()
            .take(MAX_COMPLETE_STREAM_PROMPT_CHARS)
            .collect();

        let mut out = self
            .complete_with_reasoning_stream(
                &system_prompt,
                &truncated_prompt,
                on_text,
                on_reasoning,
            )
            .await?;

        out.text = if wants_json {
            strip_code_fences(&out.text).trim().to_owned()
        } else {
            out.text.trim().to_owned()
        };
        out.reasoning = out.reasoning.trim().to_owned();
        Ok(out)
    }
}

fn build_complete_stream_system_prompt(
    system: Option<&str>,
    output_language: Option<&str>,
    wants_json: bool,
    glossary: &[TranslationGlossaryItem],
) -> String {
    let mut system_prompt = match system.and_then(trim_non_empty) {
        Some(custom) => custom.to_owned(),
        None => "You are a precise, helpful AI assistant for Plume Mail. Follow the user's instructions accurately.".to_owned(),
    };
    if wants_json {
        system_prompt.push_str(
            "\nReturn ONLY valid JSON matching the exact schema requested in the user prompt. Do not translate the instructions, do not wrap in markdown fences, and do not add commentary outside the JSON.",
        );
    }
    if let Some(lang) = output_language.and_then(trim_non_empty) {
        system_prompt.push_str(&format!(
            "\nWrite human-readable prose fields in {} unless the prompt explicitly requests bilingual fields or another language.",
            describe_lang_label(lang)
        ));
    }
    let glossary_section = build_glossary_prompt_section(glossary);
    if !glossary_section.is_empty() {
        system_prompt.push_str("\n\n");
        system_prompt.push_str(&glossary_section);
    }
    system_prompt
}

fn describe_lang_label(code: &str) -> String {
    let norm = code.trim().replace('_', "-").to_ascii_lowercase();
    if norm == "zh" || norm.starts_with("zh-cn") || norm.starts_with("zh-hans") {
        "Simplified Chinese (zh-CN)".to_owned()
    } else if norm == "en" || norm.starts_with("en-") {
        "English".to_owned()
    } else if norm == "ja" || norm.starts_with("ja-") {
        "Japanese".to_owned()
    } else if norm == "ko" || norm.starts_with("ko-") {
        "Korean".to_owned()
    } else if norm == "fr" || norm.starts_with("fr-") {
        "French".to_owned()
    } else if norm == "de" || norm.starts_with("de-") {
        "German".to_owned()
    } else if norm == "es" || norm.starts_with("es-") {
        "Spanish".to_owned()
    } else {
        code.trim().to_owned()
    }
}

fn trim_non_empty(s: &str) -> Option<&str> {
    let trimmed = s.trim();
    if trimmed.is_empty() {
        None
    } else {
        Some(trimmed)
    }
}
