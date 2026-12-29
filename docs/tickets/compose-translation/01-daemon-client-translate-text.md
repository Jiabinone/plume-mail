# Ticket 01: Daemon `ai.translate_text` RPC & Swift `PlumeClient`

- **Status**: done
- **Blocked by**: none
- **Spec**: `docs/specs/compose-translation.md`

## Scope
1. In `crates/plume-daemon/src/rpc.rs`:
   - Add RPC method `"ai.translate_text"` taking strictly `{ subject: String, body: String, target_language: Option<String> }` (no `message_id`, no `from`/`to`/`cc`, no attachments).
   - When `settings.ai.enabled` is true, instantiate `AiClient::new(settings.ai.clone(), api_key)` and call `client.translate(&p.subject, &p.body, &lang).await`, returning `AiTranslateResult { target_language, translated_subject, translated_body }`.
   - When `settings.ai.enabled` is false (demo / unconfigured mode), return a deterministic local fallback `AiTranslateResult` (matching the pattern of `"ai.translate"`).
2. In `apple/Sources/PlumeClient/PlumeClient.swift`:
   - Add `public func aiTranslateText(subject: String, body: String, targetLanguage: String) async throws -> AiTranslateResult` calling `"ai.translate_text"`.

## Acceptance Criteria
- [x] `ai.translate_text` exists in `crates/plume-daemon/src/rpc.rs` and only accepts `subject`, `body`, `target_language`.
- [x] `PlumeClient.aiTranslateText(subject:body:targetLanguage:)` exists in `apple/Sources/PlumeClient/PlumeClient.swift`.
- [x] `cargo check --workspace` passes with zero errors.
