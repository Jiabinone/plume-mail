# Ticket 01: Settings AI Provider Presets & Local Privacy Endpoint Badge

## Scope
Build a pure-Swift AI provider preset & endpoint privacy classification engine plus an Atelier preset picker & privacy badge view integrated into `Settings → AI` (`AiSettingsTab`).

## Owned Paths
- `apple/Sources/PlumeModels/AiProviderPresetEngine.swift` (new, ≤ 320 lines)
- `apple/Sources/PlumeModels/AiProviderPresetL10n.swift` (new, ≤ 180 lines)
- `apple/Sources/PlumeApp/Views/AiProviderPresetPickerView.swift` (new, ≤ 380 lines)
- `apple/Sources/PlumeApp/Views/SettingsView+AI.swift` (minimal wiring, ≤ 15 lines added; total ≤ 750 lines)
- `apple/Tests/PlumeModelsTests/AiProviderPresetTests.swift` (new, ≤ 350 lines)
- `docs/specs/settings-ai-provider-presets-and-privacy-badge.md`
- `docs/tickets/settings-ai-provider-presets-and-privacy-badge/01-settings-ai-provider-presets-and-privacy-badge.md`

## Implementation Checklist
1. **Pure Engine (`AiProviderPresetEngine.swift`)**:
   - Define `AiProviderPreset` (`id`, `name`, `baseUrl`, `defaultProtocol: OpenAiProtocol`, `suggestedModels: [String]`, `requiresApiKey: Bool`, `isLocal: Bool`, `iconName: String`).
   - Provide static catalog `AiProviderPresetEngine.presets` covering Ollama, LM Studio, OpenAI, DeepSeek, Gemini, OpenRouter, and Groq.
   - Implement `detectPreset(forBaseUrl: String) -> AiProviderPreset?` using normalized scheme/host/path matching (case-insensitive, ignoring trailing `/`).
   - Implement `classifyEndpointPrivacy(baseUrl: String) -> AiEndpointPrivacyScope` (`.localOnDevice`, `.privateLan`, `.cloudHttps`, `.insecureRemoteHttp`, `.invalidOrEmpty`), handling IPv4 loopback `127.x.x.x`, `localhost`, `::1`, `*.local`, RFC 1918 (`10.x`, `172.16-31.x`, `192.168.x`), Tailscale CGNAT (`100.64-127.x`), and plaintext `http://` warning on non-loopback hosts.
   - Implement `evaluateReadiness(baseUrl: String, model: String, hasStoredApiKey: Bool, apiKeyInput: String) -> AiConfigReadiness` returning booleans for `endpointValid`, `authSatisfied`, `modelConfigured`, `isReady`, and `privacyScope`.
   - Implement `applyPreset(_ preset: AiProviderPreset, currentModel: String) -> (baseUrl: String, apiProtocol: OpenAiProtocol, model: String)` so applying a preset updates `model` when blank or equal to any known preset model, while preserving custom user-typed model IDs if desired (or always offering 1-click suggested model chips).
2. **Bilingual L10n (`AiProviderPresetL10n.swift`)**:
   - Dedicated EN / ZH-Hans dictionary with 100% key and format-placeholder parity for section labels, privacy scope titles/subtitles, readiness pills, local/cloud badges, and suggested model hint.
3. **Atelier SwiftUI View (`AiProviderPresetPickerView.swift`)**:
   - Compact horizontal/wrapping preset chip grid with subtle local/cloud icons and active highlight border.
   - Live **Endpoint Privacy Scope Banner/Badge** reflecting `classifyEndpointPrivacy(baseUrl:)` with semantic Atelier tints (`accentSuccess` for Local On-Device, `accentWarning` for Private LAN, `accentPrimary` for Cloud HTTPS, `accentDanger` for Insecure Remote HTTP).
   - One-click **Suggested Model Chips** row for the matched preset + compact 3-item **Readiness Checklist** (`Endpoint`, `Auth`, `Model`).
4. **Minimal Wiring (`SettingsView+AI.swift`)**:
   - Embed `AiProviderPresetPickerView` inside the `if store.settings.ai.backend == .api` branch right above `protocolBinding` / `baseUrl`, passing `baseUrl`, `apiProtocol`, `model`, `hasStoredApiKey`, `apiKeyInput`, `localeCode`, and `onMutate: { markDirty() }`.
5. **Unit Tests (`AiProviderPresetTests.swift`)**:
   - Test EN/ZH L10n 100% key parity.
   - Test all 7 preset URL detections (including trailing slash and uppercase host normalization).
   - Test privacy scope classification across `http://localhost:11434/v1`, `http://127.0.0.1:1234/v1`, `http://[::1]:11434/v1`, `http://mac-studio.local:11434/v1`, `http://192.168.1.50:11434/v1`, `http://100.80.1.2:8080/v1`, `https://api.openai.com/v1`, `http://api.openai.com/v1` (insecure!), and empty/invalid strings.
   - Test readiness evaluation (local endpoint ready without API key; cloud endpoint requires API key or stored vault ID).

## Verification
- `bash scripts/check-file-lines.sh`
- `swift test --package-path apple --disable-xctest --filter AiProviderPresetTests`
- `swift build --package-path apple`
- Post-merge UI QA views: `--demo --open-settings ai` (Light/Dark × EN/ZH-Hans).
