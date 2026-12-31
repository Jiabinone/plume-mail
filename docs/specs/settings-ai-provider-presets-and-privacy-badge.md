# Settings AI Provider Presets & Local Privacy Endpoint Badge

## Problem Statement

Plume Mail's AI Assistant supports any OpenAI-compatible API endpoint (including local Ollama / LM Studio servers and cloud providers such as OpenAI, DeepSeek, Gemini, OpenRouter, and Groq). However, in `Settings → AI`, API mode currently presents raw text fields (`Base URL`, `Protocol`, `API Key`, `Model`) with zero provider presets and no visual indication of whether the configured endpoint keeps email content 100% on-device (`localhost` / `127.0.0.1`), routes over a private LAN, or sends prompts to an external cloud API (or worse, over unencrypted `http://`). Users waste time looking up base URLs and default model IDs, and privacy-conscious users lack instant verification that local LLM traffic never leaves their machine.

## Solution

Introduce a zero-dependency, pure-Swift **AI Provider Preset & Endpoint Privacy Engine** and Atelier UI strip embedded directly into `Settings → AI` (`AiSettingsTab`) when API backend is active:

1. **One-Click Provider Preset Strip (`AiProviderPresetPickerView`)**:
   - Curated presets grouped visually by **Local (On-Device)** and **Cloud**:
     - **Ollama (Local)**: `http://127.0.0.1:11434/v1`, `.chatCompletions`, suggested models `qwen2.5:7b`, `llama3.2:latest`, `gemma3:4b`, API key optional.
     - **LM Studio (Local)**: `http://127.0.0.1:1234/v1`, `.chatCompletions`, suggested models `local-model`, `qwen2.5-7b-instruct`, API key optional.
     - **OpenAI**: `https://api.openai.com/v1`, `.responses`, suggested models `gpt-4.1-mini`, `gpt-4o-mini`, `o4-mini`, API key required.
     - **DeepSeek**: `https://api.deepseek.com/v1`, `.chatCompletions`, suggested models `deepseek-chat`, `deepseek-reasoner`, API key required.
     - **Gemini (OpenAI-Compat)**: `https://generativelanguage.googleapis.com/v1beta/openai`, `.chatCompletions`, suggested models `gemini-2.5-flash`, `gemini-2.5-pro`, API key required.
     - **OpenRouter**: `https://openrouter.ai/api/v1`, `.chatCompletions`, suggested models `openai/gpt-4.1-mini`, `anthropic/claude-sonnet-4`, API key required.
     - **Groq**: `https://api.groq.com/openai/v1`, `.chatCompletions`, suggested models `llama-3.3-70b-versatile`, `qwen-qwq-32b`, API key required.
   - Clicking a preset populates `baseUrl`, `apiProtocol`, and (if empty or previously matching another preset's default) `model`, and marks settings dirty.
   - Displays quick clickable **Suggested Model Chips** for the active/detected preset so users can pick a model in one click without fetching or typing.

2. **Deterministic Endpoint Privacy Scope Badge (`AiEndpointPrivacyScope`)**:
   - Parses `baseUrl` deterministically and classifies the endpoint into one of 5 scopes:
     - `.localOnDevice` (green shield): `localhost`, `127.0.0.0/8`, `::1`, `*.local` — "100% On-Device · No external traffic".
     - `.privateLan` (amber network): RFC 1918 (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`) and CGNAT/Tailscale (`100.64.0.0/10`) — "Private LAN Endpoint".
     - `.cloudHttps` (blue globe): public `https://` endpoint — "Encrypted Cloud API".
     - `.insecureRemoteHttp` (red warning): non-loopback `http://` endpoint — "Unencrypted HTTP (Switch to HTTPS)".
     - `.invalidOrEmpty` (muted gray): empty or malformed URL.

3. **Compact AI Readiness Checklist**:
   - Live 3-dot status strip (`Endpoint`, `Auth`, `Model`) showing whether the current API configuration is ready to test/save (treating missing API key as satisfied for `.localOnDevice` endpoints!).

## User Stories

1. As a privacy-focused user running Ollama locally, I want to click "Ollama" in `Settings → AI`, see a green "100% On-Device" badge, and have `http://127.0.0.1:11434/v1` and a recommended model filled automatically without needing an API key.
2. As a user switching between DeepSeek, OpenAI, and Gemini, I want one-click provider presets and suggested model chips so I never have to memorize endpoint URLs or model strings.
3. As a security-conscious user, I want an immediate red warning if I accidentally enter an unencrypted `http://` cloud URL so my email content is never transmitted in plaintext.
4. As a bilingual user (`en` / `zh-Hans`), I want every preset badge, privacy scope explanation, and readiness status localized natively with 100% key parity.

## Architecture & Constraints

- **Zero External Dependencies**: Pure Swift `Foundation` + `SwiftUI` only.
- **Dedicated Localization**: `AiProviderPresetL10n.swift` with 100% EN/ZH-Hans key and placeholder parity (no edits needed to shared `Localizable.strings`).
- **File Size Compliance**: `SettingsView+AI.swift` is currently 731 lines; keep the integration in `SettingsView+AI.swift` to ≤ 15 lines (embedding `AiProviderPresetPickerView`) so it stays comfortably under 750/800 lines. Put all UI layout in `AiProviderPresetPickerView.swift` (≤ 380 lines) and pure logic in `AiProviderPresetEngine.swift` (≤ 320 lines).
- **Demo Mode Compatibility**: Works immediately in `--demo --open-settings ai` (Light/Dark × EN/ZH-Hans), allowing visual verification of preset selection, suggested model chips, and live privacy scope badge switching.

## Acceptance Criteria

- Selecting any of the 7 presets updates `baseUrl`, `apiProtocol`, and suggested `model`, and triggers `markDirty()`.
- `AiProviderPresetEngine.classifyEndpointPrivacy(_:)` accurately distinguishes loopback (`localhost`, `127.0.0.1`, `[::1]`, `mac.local`), RFC 1918 / Tailscale LAN, HTTPS cloud, insecure remote HTTP, and malformed/empty URLs.
- `AiProviderPresetEngine.detectPreset(forBaseUrl:)` matches normalized URLs (ignoring trailing slashes and casing).
- Readiness evaluation treats API key as optional for `.localOnDevice` endpoints and required for cloud endpoints (checking either `hasStoredVaultKey` or non-empty `apiKeyInput`).
- All unit tests in `AiProviderPresetTests.swift` pass, `bash scripts/check-file-lines.sh` passes, and `swift build --package-path apple` succeeds with zero warnings.
